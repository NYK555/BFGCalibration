package com.bfgtools.calibration.core;

import android.content.Context;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.pm.Signature;
import android.os.Build;

import com.onebitmonochrome.blacksbbox.BuildConfig;

import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.List;

final class AppIntegrity {
    private static final String EXPECTED_PACKAGE = "com.bfgtools.calibration.imported";

    // 期望的签名证书 SHA-256 白名单。
    // 构建期由 app/build.gradle 从实际使用的 release keystore 读取后注入，
    // 不再硬编码具体摘要值，避免 keystore 轮换后发布包自锁。
    private static final String[] RELEASE_CERT_SHA256 = {
            BuildConfig.RELEASE_CERT_SHA256
    };

    private AppIntegrity() {
    }

    static boolean isTrusted(Context context) {
        if (context == null || !EXPECTED_PACKAGE.equals(context.getPackageName())) return false;
        // Development builds can run from Android Studio. In a release build this
        // compile-time constant is false; the release certificate check remains mandatory.
        if (BuildConfig.DEBUG) return true;
        final List<String> allowed = allowedDigests();
        if (allowed.isEmpty()) return false;
        try {
            PackageManager packageManager = context.getPackageManager();
            PackageInfo packageInfo;
            Signature[] signatures;
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                packageInfo = packageManager.getPackageInfo(
                        context.getPackageName(), PackageManager.GET_SIGNING_CERTIFICATES);
                if (packageInfo.signingInfo == null) return false;
                signatures = packageInfo.signingInfo.hasMultipleSigners()
                        ? packageInfo.signingInfo.getApkContentsSigners()
                        : packageInfo.signingInfo.getSigningCertificateHistory();
            } else {
                packageInfo = packageManager.getPackageInfo(
                        context.getPackageName(), PackageManager.GET_SIGNATURES);
                signatures = packageInfo.signatures;
            }
            if (signatures == null) return false;
            for (Signature signature : signatures) {
                String digest = sha256(signature.toByteArray());
                if (allowed.contains(digest)) return true;
            }
        } catch (Throwable ignored) {
        }
        return false;
    }

    private static List<String> allowedDigests() {
        List<String> digests = new ArrayList<>(RELEASE_CERT_SHA256.length);
        for (String value : RELEASE_CERT_SHA256) {
            if (value == null) continue;
            String normalized = value.replace(":", "").trim().toLowerCase();
            if (!normalized.isEmpty()) digests.add(normalized);
        }
        return digests;
    }

    private static String sha256(byte[] data) throws Exception {
        byte[] digest = MessageDigest.getInstance("SHA-256").digest(data);
        StringBuilder value = new StringBuilder(digest.length * 2);
        for (byte b : digest) value.append(String.format("%02x", b & 0xff));
        return value.toString();
    }
}
