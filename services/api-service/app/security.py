"""Token verification (authentication) and role checks (authorisation)."""
from collections.abc import Callable

import jwt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

_bearer = HTTPBearer(auto_error=False)


def require_role(public_key: str, *allowed: str) -> Callable:
    def dependency(creds: HTTPAuthorizationCredentials | None = Depends(_bearer)) -> dict:
        if creds is None:
            raise HTTPException(401, "missing bearer token", {"WWW-Authenticate": "Bearer"})
        try:
            # The algorithm list is fixed here and never taken from the token header.
            claims = jwt.decode(creds.credentials, public_key, algorithms=["RS256"],
                                audience="platform", issuer="auth-service",
                                options={"require": ["exp", "sub", "aud", "iss"]})
        except jwt.PyJWTError:
            raise HTTPException(401, "invalid token", {"WWW-Authenticate": "Bearer"}) from None
        if claims.get("role") not in allowed:
            raise HTTPException(403, "not allowed for this role")
        return claims

    return dependency
