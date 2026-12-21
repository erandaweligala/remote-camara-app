package com.example.familysafety.support;

import com.example.familysafety.notification.PushMessage;
import com.example.familysafety.notification.PushSender;
import java.util.List;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CopyOnWriteArrayList;

/** Records notifications instead of calling FCM. Tokens in {@link #invalid} answer TOKEN_INVALID. */
public class CapturingPushSender implements PushSender {

    public record Sent(String token, PushMessage message) { }

    public final List<Sent> sent = new CopyOnWriteArrayList<>();
    public final Set<String> invalid = ConcurrentHashMap.newKeySet();

    @Override
    public boolean available() {
        return true;
    }

    @Override
    public Result send(String token, PushMessage message) {
        if (invalid.contains(token)) {
            return Result.TOKEN_INVALID;
        }
        sent.add(new Sent(token, message));
        return Result.SENT;
    }

    public List<Sent> to(String token) {
        return sent.stream().filter(s -> s.token().equals(token)).toList();
    }
}
