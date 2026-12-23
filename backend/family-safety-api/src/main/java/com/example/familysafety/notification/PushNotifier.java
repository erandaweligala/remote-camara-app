package com.example.familysafety.notification;

import com.example.familysafety.common.crypto.DataEncryptor;
import com.example.familysafety.device.Device;
import com.example.familysafety.device.DeviceRepository;
import com.example.familysafety.family.FamilyMember;
import com.example.familysafety.family.FamilyMemberRepository;
import com.example.familysafety.realtime.FamilyEvent;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.core.task.TaskExecutor;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionPhase;
import org.springframework.transaction.event.TransactionalEventListener;

/**
 * Turns a few family events into notifications for the family's guardians. Only events a parent would want to
 * know about while the app is closed are sent; everything else stays a live in-app update. Runs on the instance
 * where the change happened (never once per instance) and off the request thread.
 */
@Component
public class PushNotifier {

    private static final Logger log = LoggerFactory.getLogger(PushNotifier.class);
    static final String TITLE = "Family Safety";

    private final PushSender sender;
    private final PushTokenRepository tokens;
    private final FamilyMemberRepository members;
    private final DeviceRepository devices;
    private final DataEncryptor encryptor;
    private final TaskExecutor executor;

    public PushNotifier(PushSender sender, PushTokenRepository tokens, FamilyMemberRepository members,
                        DeviceRepository devices, DataEncryptor encryptor,
                        @Qualifier("pushExecutor") TaskExecutor executor) {
        this.sender = sender;
        this.tokens = tokens;
        this.members = members;
        this.devices = devices;
        this.encryptor = encryptor;
        this.executor = executor;
    }

    @TransactionalEventListener(phase = TransactionPhase.AFTER_COMMIT, fallbackExecution = true)
    public void onEvent(FamilyEvent event) {
        if (sender.available() && isNotifiable(event)) {
            executor.execute(() -> deliver(event));
        }
    }

    static boolean isNotifiable(FamilyEvent e) {
        Object reason = e.payload().get("reason");
        return switch (e.type()) {
            case DEVICE_STATUS_CHANGED -> "SHARING_PAUSED".equals(reason)
                    || ("UNLINKED".equals(reason) && "DEVICE".equals(e.payload().get("initiatedBy")));
            // A phone that only reports while its app is open goes quiet every time the app closes: not news.
            case DEVICE_OFFLINE -> Boolean.TRUE.equals(e.payload().get("backgroundReporting"));
            case SCREEN_TIME_LIMIT_REACHED -> true;
            default -> false;
        };
    }

    void deliver(FamilyEvent event) {
        try {
            String deviceName = devices.findById(event.deviceId()).map(Device::getDeviceName).orElse("A device");
            PushMessage message = new PushMessage(TITLE, body(event, deviceName), data(event));
            List<UUID> guardians = members
                    .findByFamilyIdAndStatusOrderByCreatedAt(event.familyId(), FamilyMember.Status.ACTIVE).stream()
                    .map(FamilyMember::getUserId)
                    .filter(Objects::nonNull)
                    .toList();
            for (PushToken token : tokens.findByUserIdIn(guardians)) {
                PushSender.Result result = sender.send(encryptor.decrypt(token.getTokenEnc()), message);
                if (result == PushSender.Result.TOKEN_INVALID) {
                    tokens.deleteById(token.getId()); // app uninstalled or token rotated
                }
            }
        } catch (RuntimeException e) {
            log.warn("Could not deliver {} notification: {}", event.type(), e.getClass().getSimpleName());
        }
    }

    static String body(FamilyEvent e, String deviceName) {
        Object reason = e.payload().get("reason");
        if (e.type() == FamilyEvent.Type.DEVICE_OFFLINE) {
            return deviceName + " hasn't checked in for a while.";
        }
        if (e.type() == FamilyEvent.Type.SCREEN_TIME_LIMIT_REACHED) {
            Object limit = e.payload().get("dailyLimitMinutes");
            return deviceName + " reached today's screen-time limit"
                    + (limit instanceof Number n ? " of " + limitText(n.intValue()) : "") + ".";
        }
        if ("SHARING_PAUSED".equals(reason)) {
            return "APP_USAGE".equals(e.payload().get("capability"))
                    ? deviceName + " paused sharing app usage."
                    : deviceName + " paused sharing its status.";
        }
        return deviceName + " was unlinked from your family on the phone.";
    }

    static String limitText(int minutes) {
        int h = minutes / 60;
        int m = minutes % 60;
        if (h == 0) {
            return m + " min";
        }
        return m == 0 ? h + " h" : h + " h " + m + " min";
    }

    private static Map<String, String> data(FamilyEvent e) {
        Map<String, String> data = new LinkedHashMap<>();
        data.put("type", e.type().name());
        data.put("familyId", e.familyId().toString());
        if (e.deviceId() != null) {
            data.put("deviceId", e.deviceId().toString());
        }
        return data;
    }
}
