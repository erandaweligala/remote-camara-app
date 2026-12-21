package com.example.familysafety.common.crypto;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.HexFormat;

/**
 * Generation and hashing of high-entropy secrets (refresh tokens, device credentials, pairing codes).
 * Only SHA-256 hashes are persisted; secrets are returned to the client exactly once.
 * A fast hash (not a password KDF) is appropriate because every secret has >= 60 bits of random entropy.
 */
public final class SecureTokens {

    /** Crockford base32: no I, L, O, U, so codes are easy to read aloud and type. */
    private static final char[] CROCKFORD = "0123456789ABCDEFGHJKMNPQRSTVWXYZ".toCharArray();
    private static final SecureRandom RANDOM = new SecureRandom();

    private SecureTokens() {
    }

    /** URL-safe random token with a type prefix, e.g. {@code fsd_...} for device credentials. */
    public static String randomToken(String prefix, int bytes) {
        byte[] buf = new byte[bytes];
        RANDOM.nextBytes(buf);
        return prefix + Base64.getUrlEncoder().withoutPadding().encodeToString(buf);
    }

    /** Human-enterable code (Crockford base32, 5 bits per char), grouped as XXXX-XXXX-XXXX. */
    public static String pairingCode(int length) {
        StringBuilder sb = new StringBuilder(length + length / 4);
        for (int i = 0; i < length; i++) {
            if (i > 0 && i % 4 == 0) {
                sb.append('-');
            }
            sb.append(CROCKFORD[RANDOM.nextInt(CROCKFORD.length)]);
        }
        return sb.toString();
    }

    /** Canonicalises a typed or scanned code: drops separators, upper-cases, maps confusable letters. */
    public static String normalizePairingCode(String input) {
        if (input == null) {
            return "";
        }
        StringBuilder sb = new StringBuilder(input.length());
        for (char c : input.toUpperCase().toCharArray()) {
            switch (c) {
                case 'O' -> sb.append('0');
                case 'I', 'L' -> sb.append('1');
                case '-', ' ', '\t' -> { }
                default -> sb.append(c);
            }
        }
        return sb.toString();
    }

    public static String sha256Hex(String value) {
        try {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            return HexFormat.of().formatHex(md.digest(value.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256 unavailable", e);
        }
    }
}
