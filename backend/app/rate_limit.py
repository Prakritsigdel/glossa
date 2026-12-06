"""Small in-memory login rate limiter.

The limiter protects the login endpoint from straightforward credential
guessing without permanently locking accounts. It uses a rolling 60-second
window and both normalized email and direct client IP keys.

Limitation: this implementation is process-local. A distributed production
deployment must place rate limiting behind shared infrastructure such as a
reverse proxy or Redis-backed limiter.
"""

from __future__ import annotations

import threading
import time
from collections import deque
from dataclasses import dataclass


@dataclass(frozen=True)
class LoginRateLimitPolicy:
    window_seconds: int = 60
    max_attempts: int = 5
    max_tracked_keys: int = 10000


class LoginRateLimiter:
    def __init__(self, policy: LoginRateLimitPolicy | None = None) -> None:
        self._policy = policy or LoginRateLimitPolicy()
        self._lock = threading.RLock()
        self._attempts: dict[str, deque[float]] = {}

    def _prune(self, key: str, now: float) -> deque[float] | None:
        attempts = self._attempts.get(key)
        if attempts is None:
            return None
        cutoff = now - self._policy.window_seconds
        while attempts and attempts[0] <= cutoff:
            attempts.popleft()
        if not attempts:
            self._attempts.pop(key, None)
            return None
        return attempts

    def _prune_all(self, now: float) -> None:
        if len(self._attempts) <= self._policy.max_tracked_keys:
            return
        cutoff = now - self._policy.window_seconds
        for key in list(self._attempts):
            attempts = self._attempts.get(key)
            if attempts is None:
                continue
            while attempts and attempts[0] <= cutoff:
                attempts.popleft()
            if not attempts:
                self._attempts.pop(key, None)
        # Defensive bound: never grow without limit even if many keys stay hot.
        while len(self._attempts) > self._policy.max_tracked_keys:
            self._attempts.pop(next(iter(self._attempts)))

    def is_blocked(self, key: str, now: float | None = None) -> bool:
        current = now if now is not None else time.monotonic()
        with self._lock:
            attempts = self._prune(key, current)
            return attempts is not None and len(attempts) >= self._policy.max_attempts

    def retry_after(self, key: str, now: float | None = None) -> int:
        current = now if now is not None else time.monotonic()
        with self._lock:
            attempts = self._prune(key, current)
            if attempts is None:
                return 0
            cutoff = current - self._policy.window_seconds
            while attempts and attempts[0] <= cutoff:
                attempts.popleft()
            if not attempts:
                self._attempts.pop(key, None)
                return 0
            if len(attempts) < self._policy.max_attempts:
                return 0
            return max(0, int(attempts[0] + self._policy.window_seconds - current))

    def record_failure(self, key: str, now: float | None = None) -> None:
        current = now if now is not None else time.monotonic()
        with self._lock:
            self._prune_all(current)
            attempts = self._attempts.setdefault(key, deque())
            attempts.append(current)

    def acquire(self, key: str, now: float | None = None) -> tuple[bool, int, float | None]:
        """Atomically check and record an attempt.

        Returns (allowed, retry_after_seconds, token). When not allowed, token is
        None and no attempt is recorded. When allowed, the attempt is recorded
        immediately so concurrent requests cannot bypass the limit. Call
        `release` on success when the attempt should not count as a failure.
        """
        current = now if now is not None else time.monotonic()
        with self._lock:
            attempts = self._prune(key, current)
            if attempts is not None and len(attempts) >= self._policy.max_attempts:
                retry_after = 0
                if attempts:
                    retry_after = max(0, int(attempts[0] + self._policy.window_seconds - current))
                return False, retry_after, None
            self._prune_all(current)
            attempts = self._attempts.setdefault(key, deque())
            attempts.append(current)
            return True, 0, current

    def release(self, key: str, token: float | None) -> None:
        """Remove a previously acquired successful attempt token."""
        if token is None:
            return
        with self._lock:
            attempts = self._attempts.get(key)
            if attempts is None:
                return
            try:
                attempts.remove(token)
            except ValueError:
                return
            if not attempts:
                self._attempts.pop(key, None)

    def reset(self, key: str) -> None:
        with self._lock:
            self._attempts.pop(key, None)


login_rate_limiter = LoginRateLimiter()