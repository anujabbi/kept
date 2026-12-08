package com.example.kept.core.data

import com.example.kept.core.data.account.AccountRepository
import com.example.kept.core.data.db.KeptDatabase
import com.example.kept.core.data.prefs.KeptPreferences
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/**
 * "Start fresh" after a restore (#319): deletes everything Android brought back, so the phone is as
 * a new install. Every table (habits, check-ins, days, gallery, weekly goals, exceptions), the proof
 * photos, a restored sign-in (on the phone only, no server call), then the preferences (streak,
 * Sprig, onboarding). The caller clears the [RestoreGate] after this returns, so a crash part way
 * asks again rather than leaving half the data.
 */
class LocalDataWiper(
    private val db: KeptDatabase,
    private val prefs: KeptPreferences,
    private val account: AccountRepository,
    private val filesDir: File,
) {
    suspend fun wipe() = withContext(Dispatchers.IO) {
        db.clearAllTables()
        File(filesDir, PROOF_DIR).deleteRecursively()
        account.clearOnPhone()
        prefs.clearAll()
    }

    private companion object {
        /** Where `PhotoProof` keeps proof photos. */
        const val PROOF_DIR = "proof"
    }
}
