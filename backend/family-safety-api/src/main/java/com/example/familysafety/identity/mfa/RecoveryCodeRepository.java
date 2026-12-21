package com.example.familysafety.identity.mfa;

import jakarta.persistence.LockModeType;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface RecoveryCodeRepository extends JpaRepository<RecoveryCode, UUID> {

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select r from RecoveryCode r where r.userId = :userId and r.codeHash = :hash and r.usedAt is null")
    Optional<RecoveryCode> findUnusedForUpdate(UUID userId, String hash);

    @Query("select count(r) from RecoveryCode r where r.userId = :userId and r.usedAt is null")
    long countUnused(UUID userId);

    @Modifying
    @Query("delete from RecoveryCode r where r.userId = :userId")
    int deleteAllForUser(UUID userId);
}
