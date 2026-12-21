package com.example.familysafety.notification;

import java.util.Map;

/** What a parent's phone shows. Keep text short and free of precise data; {@code data} carries ids only. */
public record PushMessage(String title, String body, Map<String, String> data) {
}
