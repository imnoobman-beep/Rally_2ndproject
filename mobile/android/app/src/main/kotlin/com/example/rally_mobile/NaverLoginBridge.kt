package com.example.rally_mobile

import android.app.Activity
import com.navercorp.nid.NidOAuth
import com.navercorp.nid.core.data.datastore.NidOAuthInitializingCallback
import com.navercorp.nid.oauth.domain.vo.LoginResult
import com.navercorp.nid.oauth.domain.vo.NidScope
import com.navercorp.nid.oauth.util.NidLoginCallback
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Uses the v6 public client; no client secret is embedded in the APK. */
class NaverLoginBridge(private val activity: Activity, messenger: BinaryMessenger) {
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
            try {
                if (readyClient == clientId) {
                    requestLogin()
                } else {
                    NidOAuth.setLogEnabled(false)
                    NidOAuth.initialize(activity, clientId, "RALLY",
                        callback = object : NidOAuthInitializingCallback {
                            override fun onSuccess() {
                                readyClient = clientId
                                requestLogin()
                            }
                            override fun onFailure(e: Exception) {
                                finishError("NAVER_INIT")
                            }
                        })
                }
            } catch (_: Exception) {
                finishError("NAVER_INIT")
            }
        }
    }

    private fun requestLogin() {
        try {
            NidOAuth.requestLogin(activity, object : NidLoginCallback {
                override fun onSuccess(result: LoginResult) {
                    val token = result.idToken?.rawValue
                    if (token.isNullOrBlank()) {
                        finishError("NAVER_ID_TOKEN")
                        return
                    }
                    activity.runOnUiThread {
                        val reply = pending
                        pending = null
                        reply?.success(mapOf("idToken" to token, "accessToken" to result.accessToken))
                    }
                }

                override fun onFailure(errorCode: String, errorDesc: String) {
                    finishError("NAVER_LOGIN")
                }
            }, scopes = setOf(NidScope.Profile, NidScope.OpenID))
        } catch (_: Exception) {
            finishError("NAVER_LOGIN")
        }
    }

    private fun finishError(code: String) {
        activity.runOnUiThread {
            val reply = pending
            pending = null
            reply?.error(code, "Naver authentication failed or was canceled", null)
        }
    }
}
