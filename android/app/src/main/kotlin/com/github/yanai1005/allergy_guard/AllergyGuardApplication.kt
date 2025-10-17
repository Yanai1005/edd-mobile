package com.github.yanai1005.allergy_guard

import android.app.Application
import android.util.Log

class AllergyGuardApplication : Application() {
    
    companion object {
        private const val TAG = "AllergyGuardApp"
    }
    
    override fun onCreate() {
        super.onCreate()
        
        Log.d(TAG, "═══════════════════════════════════════════════")
        Log.d(TAG, "Allergy Guard Application starting...")
        Log.d(TAG, "Using rule-based allergen detection system")
        Log.d(TAG, "═══════════════════════════════════════════════")
    }
}
