package com.example.familysafety.pairing;

import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface PairingRequestRepository extends JpaRepository<PairingRequest, UUID> {

    Optional<PairingRequest> findByTokenHash(String tokenHash);

    /**
     * Atomically marks the token consumed. Returns 1 for exactly one caller even under concurrent
     * redemption attempts; 0 if it is unknown, expired or already used (replay).
     */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("""
            update PairingRequest p set p.consumedAt = :now
            where p.tokenHash = :tokenHash and p.consumedAt is null and p.expiresAt > :now""")
    int consume(String tokenHash, Instant now);
}
