package com.example.familysafety.device;

import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface DeviceCredentialRepository extends JpaRepository<DeviceCredential, UUID> {

    Optional<DeviceCredential> findByCredentialHash(String credentialHash);

    @Modifying
    @Query("update DeviceCredential c set c.revokedAt = :now where c.deviceId = :deviceId and c.revokedAt is null")
    int revokeAllForDevice(UUID deviceId, Instant now);
}
