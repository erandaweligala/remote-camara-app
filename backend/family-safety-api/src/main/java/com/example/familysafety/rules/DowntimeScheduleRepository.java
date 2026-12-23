package com.example.familysafety.rules;

import java.time.LocalDate;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface DowntimeScheduleRepository extends JpaRepository<DowntimeSchedule, UUID> {

    List<DowntimeSchedule> findByDeviceIdOrderByDayOfWeekAscStartTimeAsc(UUID deviceId);

    @Modifying(flushAutomatically = true)
    @Query("DELETE FROM DowntimeSchedule d WHERE d.deviceId = :deviceId")
    int deleteByDevice(@Param("deviceId") UUID deviceId);

    /** Records an alert once per device, day and kind. @return 1 if this call recorded it, 0 if it already was. */
    @Modifying
    @Query(value = """
            INSERT INTO screen_time_alerts (device_id, alert_date, kind, sent_at)
            VALUES (:deviceId, :date, :kind, :now)
            ON CONFLICT DO NOTHING
            """, nativeQuery = true)
    int recordAlert(@Param("deviceId") UUID deviceId, @Param("date") LocalDate date, @Param("kind") String kind,
                    @Param("now") Instant now);
}
