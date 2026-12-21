package com.example.familysafety.notification;

import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface PushTokenRepository extends JpaRepository<PushToken, UUID> {

    Optional<PushToken> findByTokenHash(String tokenHash);

    List<PushToken> findByUserIdIn(Collection<UUID> userIds);

    List<PushToken> findByUserId(UUID userId);

    long deleteByTokenHashAndUserId(String tokenHash, UUID userId);
}
