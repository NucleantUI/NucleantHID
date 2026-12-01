"""SHA-512 crypt (``$6$``), the password hash Linux keeps in /etc/shadow.

cloud-init takes a user's password hashed this way, so the plain password
never lands on the SD card. Python 3.13 no longer has the ``crypt`` module,
hence this: the algorithm as Ulrich Drepper specified it.
"""

import hashlib
import secrets

_ALPHABET = "./0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
_DEFAULT_ROUNDS = 5000


def sha512_crypt(password: str, salt: str | None = None, rounds: int | None = None) -> str:
    """Hash ``password``; a random 16-character salt unless one is given."""
    if salt is None:
        salt = "".join(secrets.choice(_ALPHABET) for _ in range(16))
    key = password.encode()
    salt_bytes = salt.encode()[:16]
    custom_rounds = rounds is not None
    rounds = min(max(rounds or _DEFAULT_ROUNDS, 1000), 999_999_999)

    b = hashlib.sha512(key + salt_bytes + key).digest()

    a = hashlib.sha512(key + salt_bytes)
    length = len(key)
    while length > 64:
        a.update(b)
        length -= 64
    a.update(b[:length])
    length = len(key)
    while length > 0:
        a.update(b if length & 1 else key)
        length >>= 1
    a_digest = a.digest()

    dp = hashlib.sha512(key * len(key)).digest()
    p = (dp * (len(key) // 64 + 1))[: len(key)]
    ds = hashlib.sha512(salt_bytes * (16 + a_digest[0])).digest()
    s = (ds * (len(salt_bytes) // 64 + 1))[: len(salt_bytes)]

    c = a_digest
    for round_ in range(rounds):
        h = hashlib.sha512()
        h.update(p if round_ & 1 else c)
        if round_ % 3:
            h.update(s)
        if round_ % 7:
            h.update(p)
        h.update(c if round_ & 1 else p)
        c = h.digest()

    encoded = []
    for i in range(21):
        # (0, 21, 42), (22, 43, 1), (44, 2, 23), (3, 24, 45), …
        triple = (i, i + 21, i + 42)
        rotation = i % 3
        first, second, third = triple[rotation:] + triple[:rotation]
        encoded.append(_b64(c[first], c[second], c[third], 4))
    encoded.append(_b64(0, 0, c[63], 2))

    prefix = f"$6$rounds={rounds}$" if custom_rounds else "$6$"
    return prefix + salt_bytes.decode() + "$" + "".join(encoded)


def _b64(byte2: int, byte1: int, byte0: int, count: int) -> str:
    value = (byte2 << 16) | (byte1 << 8) | byte0
    characters = []
    for _ in range(count):
        characters.append(_ALPHABET[value & 0x3F])
        value >>= 6
    return "".join(characters)
