package com.example.rally_mobile

import android.app.Activity
import android.os.Handler
import android.os.Looper
import com.navercorp.nid.oauth.domain.vo.NidOAuthLoginState
import com.navercorp.nid.NidOAuth
import com.navercorp.nid.core.data.datastore.NidOAuthInitializingCallback
import com.navercorp.nid.oauth.domain.vo.LoginResult
import com.navercorp.nid.oauth.domain.vo.NidScope
import com.navercorp.nid.oauth.util.NidLoginCallback
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Uses the v6 public client; no client secret is embedded in the APK. */
class NaverLoginBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val handler = Handler(Looper.getMainLooper())
    private var readyClient: String? = null
    private var pending: MethodChannel.Result? = null

    init {
        MethodChannel(messenger, "rally/naver_login").setMethodCallHandler { call, reply ->
            if (call.method != "login") {
                reply.notImplemented()
                return@setMethodCallHandler
            }
            val clientId = call.argument<String>("clientId")
            if (clientId.isNullOrBlank() || pending != null) {
                reply.error("NAVER_CONFIG", "Naver client is missing or busy", null)
                return@setMethodCallHandler
            }
            pending = reply
            // SDK v6 can return without a callback when its DataStore is not ready.
            handler.postDelayed({ finishError(reply, "NAVER_TIMEOUT") }, 120_000L)
            try {
                if (readyClient == clientId) {
                    waitUntilReady(reply)
                } else {
                    NidOAuth.setLogEnabled(false)
                    NidOAuth.initialize(activity, clientId, "RALLY",
                        callback = object : NidOAuthInitializingCallback {
                            override fun onSuccess() {
                                readyClient = clientId
                                // SDK registers its lifecycle observer after init callback returns.
                                handler.post { waitUntilReady(reply) }
                            }
                            override fun onFailure(e: Exception) {
                                finishError(reply, "NAVER_INIT")
                            }
                        })
                }
            } catch (_: Exception) {
                finishError(reply, "NAVER_INIT")
            }
        }
    }

    private fun waitUntilReady(reply: MethodChannel.Result, attempt: Int = 0) {
        if (pending !== reply) return
        if (activity.isFinishing || activity.isDestroyed) {
            finishError(reply, "NAVER_ACTIVITY")
            return
        }
        try {
            when (NidOAuth.getState()) {
                NidOAuthLoginState.NEED_INIT, NidOAuthLoginState.OAUTH_DATA_INITIALIZING -> {
                    if (attempt >= 50) {
                        readyClient = null
                        finishError(reply, "NAVER_NOT_READY")
                    } else {
                        handler.postDelayed({ waitUntilReady(reply, attempt + 1) }, 200L)
                    }
                }
                else -> requestLogin(reply)
            }
        } catch (_: Exception) {
            readyClient = null
            finishError(reply, "NAVER_INIT")
        }
    }

    private fun requestLogin(reply: MethodChannel.Result) {
        try {
            NidOAuth.requestLogin(activity, object : NidLoginCallback {
                override fun onSuccess(result: LoginResult) {
                    val token = result.idToken?.rawValue
                    if (token.isNullOrBlank()) {
                        finishError(reply, "NAVER_ID_TOKEN")
                        return
                    }
                    activity.runOnUiThread {
                        if (pending !== reply) return@runOnUiThread
                        pending = null
                        reply.success(mapOf("idToken" to token, "accessToken" to result.accessToken))
                    }
                }

                override fun onFailure(errorCode: String, errorDesc: String) {
                    val safeCode = if (errorCode.matches(Regex("[A-Za-z0-9_-]{1,40}"))) errorCode else "UNKNOWN"
                    finishError(reply, "NAVER_LOGIN_$safeCode")
                }
            }, scopes = setOf(NidScope.Profile, NidScope.OpenID))
        } catch (_: Exception) {
            finishError(reply, "NAVER_LOGIN")
        }
    }

    private fun finishError(reply: MethodChannel.Result, code: String) {
        activity.runOnUiThread {
            if (pending !== reply) return@runOnUiThread
            pending = null
            reply.error(code, "Naver authentication failed or was canceled", null)
        }
    }
}
