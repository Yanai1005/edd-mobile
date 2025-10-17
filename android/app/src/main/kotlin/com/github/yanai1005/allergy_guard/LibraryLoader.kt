package com.github.yanai1005.allergy_guard

import android.content.Context
import android.util.Log
import java.io.File

/**
 * Native library loader with RTLD_GLOBAL support
 */
object NativeLibraryLoader {
    private const val TAG = "NativeLibraryLoader"
    
    init {
        try {
            System.loadLibrary("mlc_native_loader")
            Log.d(TAG, "✓ Native loader library loaded")
        } catch (e: Throwable) {
            Log.e(TAG, "✗ Failed to load mlc_native_loader", e)
        }
    }
    
    /**
     * Load a library with RTLD_GLOBAL flag using dlopen
     * @param libPath Absolute path to the library file
     * @return true if successful, false otherwise
     */
    @JvmStatic
    private external fun loadWithGlobalFlag(libPath: String): Boolean
    
    /**
     * Get the native library directory for the current app
     */
    private fun getNativeLibraryDir(context: Context): String {
        return context.applicationInfo.nativeLibraryDir
    }
    
    /**
     * Load a system library by name with RTLD_GLOBAL flag
     * @param context Application context
     * @param libName Library name without "lib" prefix and ".so" suffix
     * @return true if successful, false otherwise
     */
    @JvmStatic
    fun loadLibraryGlobal(context: Context, libName: String): Boolean {
        return try {
            val nativeLibDir = getNativeLibraryDir(context)
            val libFileName = System.mapLibraryName(libName)
            val libPath = File(nativeLibDir, libFileName).absolutePath
            
            Log.d(TAG, "Attempting to load library globally: $libName")
            Log.d(TAG, "Library path: $libPath")
            Log.d(TAG, "File exists: ${File(libPath).exists()}")
            
            val result = loadWithGlobalFlag(libPath)
            if (result) {
                Log.d(TAG, "✓ Successfully loaded $libName with RTLD_GLOBAL")
            } else {
                Log.e(TAG, "✗ Failed to load $libName with RTLD_GLOBAL")
            }
            result
        } catch (e: Throwable) {
            Log.e(TAG, "✗ Exception loading library $libName", e)
            false
        }
    }
}
