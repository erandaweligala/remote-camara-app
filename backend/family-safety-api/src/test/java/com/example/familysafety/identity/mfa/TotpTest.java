package com.example.familysafety.identity.mfa;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.charset.StandardCharsets;
import org.junit.jupiter.api.Test;

class TotpTest {

    /** RFC 6238 Appendix B, SHA-1 test vectors (8 digits). */
    @Test
    void matchesRfc6238Vectors() {
        byte[] key = "12345678901234567890".getBytes(StandardCharsets.US_ASCII);
        assertThat(Totp.code(key, Totp.step(59), 8)).isEqualTo("94287082");
        assertThat(Totp.code(key, Totp.step(1111111109), 8)).isEqualTo("07081804");
        assertThat(Totp.code(key, Totp.step(1111111111), 8)).isEqualTo("14050471");
        assertThat(Totp.code(key, Totp.step(1234567890), 8)).isEqualTo("89005924");
        assertThat(Totp.code(key, Totp.step(2000000000), 8)).isEqualTo("69279037");
        assertThat(Totp.code(key, Totp.step(20000000000L), 8)).isEqualTo("65353130");
    }

    @Test
    void base32RoundTrips() {
        byte[] key = "12345678901234567890".getBytes(StandardCharsets.US_ASCII);
        assertThat(Totp.base32(key)).isEqualTo("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ");
        assertThat(Totp.base32Decode("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ")).isEqualTo(key);
        String secret = Totp.newSecret();
        assertThat(secret).hasSize(32).matches("[A-Z2-7]+");
    }

    @Test
    void acceptsOneStepOfDriftButNotMore() {
        String secret = Totp.newSecret();
        byte[] key = Totp.base32Decode(secret);
        long t = 1_800_000_000L;
        long step = Totp.step(t);
        assertThat(Totp.verify(secret, Totp.code(key, step, 6), t, null)).hasValue(step);
        assertThat(Totp.verify(secret, Totp.code(key, step - 1, 6), t, null)).hasValue(step - 1);
        assertThat(Totp.verify(secret, Totp.code(key, step + 1, 6), t, null)).hasValue(step + 1);
        assertThat(Totp.verify(secret, Totp.code(key, step - 2, 6), t, null)).isEmpty();
    }

    @Test
    void rejectsReplayAndMalformedCodes() {
        String secret = Totp.newSecret();
        long t = 1_800_000_000L;
        long step = Totp.step(t);
        String code = Totp.code(Totp.base32Decode(secret), step, 6);
        assertThat(Totp.verify(secret, code, t, step)).isEmpty();
        assertThat(Totp.verify(secret, "12345", t, null)).isEmpty();
        assertThat(Totp.verify(secret, "abcdef", t, null)).isEmpty();
        assertThat(Totp.verify(secret, null, t, null)).isEmpty();
    }
}
