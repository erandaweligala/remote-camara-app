package com.example.familysafety.common.web;

import jakarta.servlet.http.HttpServletRequest;

public final class ClientIp {

    private ClientIp() {
    }

    /**
     * Remote address as seen by the servlet container. Forwarded headers are honoured only via
     * server.forward-headers-strategy, so the edge proxy must overwrite (not append) X-Forwarded-For.
     */
    public static String of(HttpServletRequest request) {
        return request.getRemoteAddr();
    }
}
