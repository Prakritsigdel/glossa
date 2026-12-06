"""Shared pytest configuration for backend tests.

Production settings reject a weak or missing JWT secret. For deterministic
local test runs, provide a strong process-local test secret unless the
environment already supplies one. This is not used by production.
"""

import os
import secrets

os.environ.setdefault("JWT_SECRET", secrets.token_urlsafe(48))