package com.example.familysafety.device;

import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface DeviceRepository extends JpaRepository<Device, UUID> {

    List<Device> findByFamilyIdAndStatusNotOrderByCreatedAt(UUID familyId, Device.Status excluded);

    /** @return 1 if this call moved the device from offline to online (so exactly one caller emits the event). */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "UPDATE devices SET online = true, last_seen_at = :now WHERE id = :id AND NOT online",
            nativeQuery = true)
    int markOnline(@Param("id") UUID id, @Param("now") Instant now);

    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "UPDATE devices SET last_seen_at = GREATEST(last_seen_at, :now) WHERE id = :id",
            nativeQuery = true)
    int touch(@Param("id") UUID id, @Param("now") Instant now);

    /** Applies a status reading only if it is newer than the stored one (late or replayed uploads are ignored). */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = """
            UPDATE devices
            SET battery_percent = :battery, is_charging = :charging, network_type = :network,
                telemetry_recorded_at = :recordedAt
            WHERE id = :id AND (telemetry_recorded_at IS NULL OR telemetry_recorded_at < :recordedAt)
            """, nativeQuery = true)
    int updateSnapshot(@Param("id") UUID id, @Param("battery") int battery, @Param("charging") boolean charging,
                       @Param("network") String network, @Param("recordedAt") Instant recordedAt);

    /** Used when the child pauses status sharing: the parent must stop seeing the last values too. */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = """
            UPDATE devices
            SET online = false, battery_percent = NULL, is_charging = NULL, network_type = NULL,
                telemetry_recorded_at = NULL
            WHERE id = :id
            """, nativeQuery = true)
    int clearStatus(@Param("id") UUID id);
}
