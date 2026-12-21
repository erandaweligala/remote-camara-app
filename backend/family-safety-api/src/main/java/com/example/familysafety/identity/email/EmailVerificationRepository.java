package com.example.familysafety.identity.email;

import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface EmailVerificationRepository extends JpaRepository<EmailVerification, UUID> {

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("""
            select v from EmailVerification v
            where v.userId = :userId and v.consumedAt is null
            order by v.createdAt desc""")
    List<EmailVerification> findLatestOpenForUpdate(UUID userId, Pageable pageable);

    /** Only the newest code is valid: older ones are retired when a new one is sent. */
    @Modifying
    @Query("update EmailVerification v set v.consumedAt = :now where v.userId = :userId and v.consumedAt is null")
    int retireOpen(UUID userId, Instant now);
}
