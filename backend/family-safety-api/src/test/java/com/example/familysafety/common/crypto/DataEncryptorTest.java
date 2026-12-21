package com.example.familysafety.common.crypto;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.example.familysafety.common.security.SecurityProperties;
import java.time.Duration;
import java.util.Base64;
import org.junit.jupiter.api.Test;

class DataEncryptorTest {

    private static SecurityProperties props(String key) {
        return new SecurityProperties("x".repeat(32), "iss", Duration.ofMinutes(15), Duration.ofDays(30),
                Duration.ofDays(365), Duration.ofMinutes(5), key);
    }

    private final DataEncryptor encryptor = new DataEncryptor(props(Base64.getEncoder().encodeToString(new byte[32])));

    @Test
    void roundTripsWithRandomIv() {
        String a = encryptor.encrypt("JBSWY3DPEHPK3PXP");
        String b = encryptor.encrypt("JBSWY3DPEHPK3PXP");
        assertThat(a).startsWith("v1:").isNotEqualTo(b).doesNotContain("JBSWY3DPEHPK3PXP");
        assertThat(encryptor.decrypt(a)).isEqualTo("JBSWY3DPEHPK3PXP");
    }

    @Test
    void detectsTampering() {
        byte[] raw = Base64.getDecoder().decode(encryptor.encrypt("secret").substring(3));
        raw[raw.length - 1] ^= 1;
        assertThatThrownBy(() -> encryptor.decrypt("v1:" + Base64.getEncoder().encodeToString(raw)))
                .isInstanceOf(IllegalStateException.class);
    }

    @Test
    void rejectsWrongKeyLength() {
        assertThatThrownBy(() -> props(Base64.getEncoder().encodeToString(new byte[16])))
                .hasMessageContaining("exactly 32 random bytes");
    }
}
