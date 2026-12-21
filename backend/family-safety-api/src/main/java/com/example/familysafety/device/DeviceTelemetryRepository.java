package com.example.familysafety.device;

import java.time.Instant;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface DeviceTelemetryRepository extends JpaRepository<DeviceTelemetry, UUID> {

    long countByDeviceId(UUID deviceId);

    @Modifying
    @Query(value = "DELETE FROM device_telemetry WHERE received_at < :cutoff", nativeQuery = true)
    int deleteReceivedBefore(@Param("cutoff") Instant cutoff);
}
