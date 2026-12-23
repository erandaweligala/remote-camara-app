package com.example.familysafety.usage;

import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface AppUsageDailyRepository extends JpaRepository<AppUsageDaily, UUID> {

    List<AppUsageDaily> findByDeviceIdAndUsageDateBetweenOrderByUsageDateAscForegroundSecondsDesc(
            UUID deviceId, LocalDate from, LocalDate to);

    long countByDeviceId(UUID deviceId);

    @Modifying(flushAutomatically = true)
    @Query("DELETE FROM AppUsageDaily u WHERE u.deviceId = :deviceId AND u.usageDate = :date")
    int deleteDay(@Param("deviceId") UUID deviceId, @Param("date") LocalDate date);

    @Query("SELECT MAX(u.recordedAt) FROM AppUsageDaily u WHERE u.deviceId = :deviceId")
    Optional<Instant> lastRecordedAt(@Param("deviceId") UUID deviceId);

    @Modifying
    @Query(value = "DELETE FROM app_usage_daily WHERE usage_date < :cutoff", nativeQuery = true)
    int deleteBefore(@Param("cutoff") LocalDate cutoff);
}
