"""Targeted authentication validation, rate limiting and JWT security tests."""

from __future__ import annotations

import os
import unittest
from datetime import timedelta
from unittest.mock import patch

import jwt
from fastapi.testclient import TestClient
from pydantic import ValidationError
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.config import Settings
from app.database import Base
from app.main import app, db_session
from app.models import User
from app.rate_limit import LoginRateLimiter, LoginRateLimitPolicy, login_rate_limiter
from app.schemas import Credentials, Registration
from app.security import create_token, hash_password


def _session_factory():
    engine = create_engine(
        "sqlite:///:memory:",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
        future=True,
    )
    Base.metadata.create_all(engine)
    return sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)


class EmailSchemaValidationTests(unittest.TestCase):
    def test_accepts_common_academic_and_organizational_domains(self):
        for email in [
            "user@gmail.com",
            "user@yahoo.com",
            "user@outlook.com",
            "student@patancollege.edu.np",
            "student@beds.ac.uk",
            "admin@example.org",
            "admin@example.net",
        ]:
            with self.subTest(email=email):
                payload = Registration(
                    name="Tester",
                    email=email,
                    password="Password123",
                )
                self.assertTrue(payload.email.endswith(
                    email.split("@", 1)[1]
                ))

    def test_rejects_malformed_addresses(self):
        for email in [
            "",
            "no-at-example.com",
            "@example.com",
            "missing-domain@",
            "spaces in@example.com",
            "leading space@example.com",
            "user@example",
        ]:
            with self.subTest(email=email):
                with self.assertRaises(ValidationError):
                    Registration(
                        name="Tester",
                        email=email,
                        password="Password123",
                    )

    def test_normalizes_surrounding_whitespace_and_case(self):
        payload = Credentials(
            email="  Learner@Example.COM ",
            password="Password123",
        )
        self.assertEqual(payload.email, "learner@example.com")


class AuthenticationRouteTests(unittest.TestCase):
    def setUp(self):
        self.session_factory = _session_factory()
        self.session = self.session_factory()
        self.session.add(
            User(
                id=1,
                name="Learner",
                email="learner@example.com",
                password_hash=hash_password("Password123"),
                active_course_id=None,
            )
        )
        self.session.commit()

        def override_db():
            db = self.session_factory()
            try:
                yield db
            finally:
                db.close()

        app.dependency_overrides[db_session] = override_db
        self.client = TestClient(app)
        login_rate_limiter.reset("email:learner@example.com")
        login_rate_limiter.reset("ip:testclient")

    def tearDown(self):
        self.client.close()
        app.dependency_overrides.clear()
        self.session.close()
        login_rate_limiter.reset("email:learner@example.com")
        login_rate_limiter.reset("ip:testclient")

    def test_supports_non_dot_com_email_registration_and_login(self):
        response = self.client.post(
            "/api/v1/auth/register",
            json={
                "name": "College Learner",
                "email": "learner@patancollege.edu.np",
                "password": "Password123",
            },
        )
        self.assertEqual(response.status_code, 201, response.text)
        self.assertEqual(
            response.json()["user"]["email"],
            "learner@patancollege.edu.np",
        )

    def test_duplicate_registration_is_rejected(self):
        for _ in range(2):
            response = self.client.post(
                "/api/v1/auth/register",
                json={
                    "name": "Duplicate",
                    "email": "learner@example.com",
                    "password": "Password123",
                },
            )
        self.assertEqual(response.status_code, 409, response.text)

    def test_existing_account_can_log_in(self):
        response = self.client.post(
            "/api/v1/auth/login",
            json={"email": "learner@example.com", "password": "Password123"},
        )
        self.assertEqual(response.status_code, 200, response.text)
        self.assertIn("access_token", response.json())

    def test_failed_logins_are_throttled_without_permanent_lock(self):
        for _ in range(5):
            response = self.client.post(
                "/api/v1/auth/login",
                json={"email": "learner@example.com", "password": "WrongPassword"},
            )
            self.assertEqual(response.status_code, 401, response.text)

        throttled = self.client.post(
            "/api/v1/auth/login",
            json={"email": "learner@example.com", "password": "Password123"},
        )
        self.assertEqual(throttled.status_code, 429, throttled.text)
        self.assertIn("Retry-After", throttled.headers)
        self.assertGreaterEqual(int(throttled.headers["Retry-After"]), 0)

        login_rate_limiter.reset("email:learner@example.com")
        login_rate_limiter.reset("ip:testclient")
        allowed = self.client.post(
            "/api/v1/auth/login",
            json={"email": "learner@example.com", "password": "Password123"},
        )
        self.assertEqual(allowed.status_code, 200, allowed.text)

    def test_successful_login_does_not_clear_ip_failures_for_other_accounts(self):
        # Register a second account from the same client IP.
        register_other = self.client.post(
            "/api/v1/auth/register",
            json={
                "name": "Other",
                "email": "other@example.com",
                "password": "Password123",
            },
        )
        self.assertEqual(register_other.status_code, 201, register_other.text)
        login_rate_limiter.reset("email:other@example.com")
        login_rate_limiter.reset("ip:testclient")

        # Accumulate failures against one account from this IP.
        for _ in range(4):
            response = self.client.post(
                "/api/v1/auth/login",
                json={"email": "learner@example.com", "password": "WrongPassword"},
            )
            self.assertEqual(response.status_code, 401, response.text)

        # Successful login to a different account should not wipe the IP history.
        ok = self.client.post(
            "/api/v1/auth/login",
            json={"email": "other@example.com", "password": "Password123"},
        )
        self.assertEqual(ok.status_code, 200, ok.text)

        # The 5th failed attempt is still within policy (limit is 5 failures).
        fifth = self.client.post(
            "/api/v1/auth/login",
            json={"email": "learner@example.com", "password": "WrongPassword"},
        )
        self.assertEqual(fifth.status_code, 401, fifth.text)

        # The next attempt is throttled because the IP already has 5 failures.
        blocked = self.client.post(
            "/api/v1/auth/login",
            json={"email": "learner@example.com", "password": "WrongPassword"},
        )
        self.assertEqual(blocked.status_code, 429, blocked.text)
        self.assertIn("Retry-After", blocked.headers)


class LoginRateLimiterTests(unittest.TestCase):
    def test_rolling_window_blocks_after_max_attempts(self):
        limiter = LoginRateLimiter(
            LoginRateLimitPolicy(window_seconds=60, max_attempts=5)
        )
        base = 1000.0
        for offset in range(5):
            limiter.record_failure("key", now=base + offset)
        self.assertTrue(limiter.is_blocked("key", now=base + 5))

    def test_old_attempts_fall_outside_window(self):
        limiter = LoginRateLimiter(
            LoginRateLimitPolicy(window_seconds=60, max_attempts=5)
        )
        base = 1000.0
        for offset in range(5):
            limiter.record_failure("key", now=base + offset)
        self.assertFalse(limiter.is_blocked("key", now=base + 61))
        self.assertEqual(limiter.retry_after("key", now=base + 61), 0)

    def test_acquire_is_atomic_and_release_restores_capacity(self):
        limiter = LoginRateLimiter(
            LoginRateLimitPolicy(window_seconds=60, max_attempts=2)
        )
        allowed1, _, token1 = limiter.acquire("key", now=100.0)
        allowed2, _, token2 = limiter.acquire("key", now=101.0)
        allowed3, retry_after, token3 = limiter.acquire("key", now=102.0)
        self.assertTrue(allowed1)
        self.assertTrue(allowed2)
        self.assertFalse(allowed3)
        self.assertIsNone(token3)
        self.assertGreaterEqual(retry_after, 0)
        limiter.release("key", token1)
        allowed4, _, token4 = limiter.acquire("key", now=103.0)
        self.assertTrue(allowed4)
        self.assertIsNotNone(token2)
        self.assertIsNotNone(token4)


class JwtConfigurationTests(unittest.TestCase):
    def test_production_rejects_default_secret(self):
        with patch.dict(
            os.environ,
            {
                "GLOSSA_CONTENT_ENVIRONMENT": "production",
                "JWT_SECRET": "dev-only-change-this-secret",
            },
        ):
            with self.assertRaises(ValidationError):
                Settings()

    def test_production_rejects_short_secret(self):
        with patch.dict(
            os.environ,
            {"GLOSSA_CONTENT_ENVIRONMENT": "production", "JWT_SECRET": "short"},
        ):
            with self.assertRaises(ValidationError):
                Settings()

    def test_production_accepts_strong_secret(self):
        secret = "a" * 40
        with patch.dict(
            os.environ,
            {"GLOSSA_CONTENT_ENVIRONMENT": "production", "JWT_SECRET": secret},
        ):
            settings = Settings()
        self.assertEqual(settings.jwt_secret, secret)

    def test_development_can_keep_existing_development_behavior(self):
        with patch.dict(
            os.environ,
            {
                "GLOSSA_CONTENT_ENVIRONMENT": "development",
                "JWT_SECRET": "local-dev-only-secret-not-used-in-production",
            },
        ):
            settings = Settings()
        self.assertEqual(settings.content_environment, "development")


class JwtVerificationTests(unittest.TestCase):
    def test_created_token_expires(self):
        from app.config import settings

        original_minutes = settings.access_token_minutes
        settings.access_token_minutes = -1
        try:
            token = create_token(1)
            with self.assertRaises(jwt.ExpiredSignatureError):
                jwt.decode(
                    token,
                    settings.jwt_secret,
                    algorithms=["HS256"],
                    leeway=timedelta(seconds=0),
                )
        finally:
            settings.access_token_minutes = original_minutes

    def test_invalid_signature_is_rejected(self):
        from app.config import settings

        forged = jwt.encode(
            {"sub": "1", "exp": 9999999999},
            "wrong-secret-" + "x" * 32,
            algorithm="HS256",
        )
        with self.assertRaises(jwt.InvalidSignatureError):
            jwt.decode(forged, settings.jwt_secret, algorithms=["HS256"])


if __name__ == "__main__":
    unittest.main()