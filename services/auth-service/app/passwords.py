"""PBKDF2-SHA256 password verification. Stored form: iterations$salt_hex$hash_hex."""
import hashlib
import hmac


def verify(password: str, stored: str) -> bool:
    iterations, salt_hex, hash_hex = stored.split("$")
    digest = hashlib.pbkdf2_hmac("sha256", password.encode(), bytes.fromhex(salt_hex), int(iterations))
    return hmac.compare_digest(digest, bytes.fromhex(hash_hex))
