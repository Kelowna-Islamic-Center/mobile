package com.kelownamasjid.wear.data

import android.content.Context
import android.content.SharedPreferences

/** Unlike the usual storage, this can be read after a restart before the watch is unlocked. */
internal fun Context.deviceProtectedPreferences(name: String): SharedPreferences =
    createDeviceProtectedStorageContext().getSharedPreferences(name, Context.MODE_PRIVATE)
