package com.example.familysafety.rules;

import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface ScreenTimeRuleRepository extends JpaRepository<ScreenTimeRule, UUID> {

    Optional<ScreenTimeRule> findByDeviceId(UUID deviceId);
}
