package com.example.familysafety.common.crypto;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.HashSet;
import java.util.Set;
import org.junit.jupiter.api.Test;

class SecureTokensTest {

    @Test
    void pairingCodeIsGroupedCrockfordBase32() {
        String code = SecureTokens.pairingCode(12);
        assertThat(code).matches("[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}");
    }

    @Test
    void pairingCodesDoNotRepeat() {
        Set<String> seen = new HashSet<>();
        for (int i = 0; i < 10_000; i++) {
            assertThat(seen.add(SecureTokens.pairingCode(12))).isTrue();
        }
    }

    @Test
    void normalizationAcceptsTypingVariants() {
        assertThat(SecureTokens.normalizePairingCode(" ab0c-1dEf ghjk "))
                .isEqualTo(SecureTokens.normalizePairingCode("ABOC-lDEF-GHJK"))
                .isEqualTo("AB0C1DEFGHJK");
    }

    @Test
    void randomTokenHasPrefixAndEntropy() {
        String t = SecureTokens.randomToken("fsd_", 32);
        assertThat(t).startsWith("fsd_").hasSize(4 + 43);
        assertThat(t).isNotEqualTo(SecureTokens.randomToken("fsd_", 32));
    }

    @Test
    void sha256IsStableHex() {
        assertThat(SecureTokens.sha256Hex("abc"))
                .isEqualTo("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
    }
}
