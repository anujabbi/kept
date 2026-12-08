package com.example.kept.core.data

import android.app.backup.BackupAgent
import android.app.backup.BackupDataInput
import android.app.backup.BackupDataOutput
import android.os.ParcelFileDescriptor

/**
 * Exists only to notice a restore (#319). With `fullBackupOnly="true"` in the manifest Android keeps
 * running Auto Backup exactly as before: the full-backup path in [BackupAgent] backs up and restores
 * the same files, and the key/value hooks below are never called.
 *
 * During a restore Android runs this in a restricted process with the base `Application`, so it
 * must not touch Hilt.
 */
class KeptBackupAgent : BackupAgent() {

    override fun onBackup(oldState: ParcelFileDescriptor?, data: BackupDataOutput?, newState: ParcelFileDescriptor?) = Unit

    override fun onRestore(data: BackupDataInput?, appVersionCode: Int, newState: ParcelFileDescriptor?) = Unit

    override fun onRestoreFinished() {
        RestoreGate(noBackupFilesDir).markRestored()
    }
}
