package com.example.kept.core.data

import java.io.File

/**
 * Remembers that Android restored KEPT's data from a backup and the person has not yet chosen what
 * to do with it (#319).
 *
 * The note is a file in `noBackupFilesDir`, which Android never backs up or restores, so it can
 * only come from [KeptBackupAgent.onRestoreFinished] on this install. An update from 2.3 (9) runs
 * no restore and so never has it.
 */
class RestoreGate(private val noBackupDir: File) {

    private val note get() = File(noBackupDir, FILE)

    fun isPending(): Boolean = note.exists()

    fun markRestored() {
        noBackupDir.mkdirs()
        note.createNewFile()
    }

    fun clear() {
        note.delete()
    }

    companion object {
        const val FILE = "restored"
    }
}
