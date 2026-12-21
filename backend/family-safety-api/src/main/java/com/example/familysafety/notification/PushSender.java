package com.example.familysafety.notification;

/** Delivers one notification to one app installation. */
public interface PushSender {

    enum Result { SENT, TOKEN_INVALID, FAILED }

    boolean available();

    Result send(String token, PushMessage message);
}
