package com.example.kept.feature.restore

import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import com.example.kept.TestViewModels
import com.example.kept.core.data.LocalDataWiper
import com.example.kept.core.data.RestoreGate
import com.example.kept.core.data.account.AccountRepository
import com.example.kept.core.data.account.AccountState
import com.example.kept.core.data.account.DeleteResult
import com.example.kept.core.data.account.SignInResult
import com.example.kept.core.data.db.GalleryEntryEntity
import com.example.kept.core.data.db.HabitEntity
import com.example.kept.core.data.db.KeptDatabase
import com.example.kept.core.data.prefs.KeptPreferences
import com.example.kept.core.domain.ProofType
import com.example.kept.core.domain.StartScreen
import com.example.kept.core.ui.KeptTheme
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * The question after Android restored a backup (#319), driven as a person would: the screen over a
 * real in-memory database, the real preferences and a real gate, and each choice tapped.
 */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], application = android.app.Application::class, qualifiers = "w412dp-h915dp-420dpi")
class RestoreBehaviourTest {

    @get:Rule val rule = createComposeRule()
    @get:Rule val tmp = TemporaryFolder()

    private val ctx = ApplicationProvider.getApplicationContext<android.app.Application>()
    private val db = Room.inMemoryDatabaseBuilder(ctx, KeptDatabase::class.java).allowMainThreadQueries().build()
    private val prefs = KeptPreferences(ctx)
    private val vms = TestViewModels()
    private lateinit var gate: RestoreGate
    private lateinit var files: File
    private var chosen: StartScreen? = null

    /** A restored sign-in, so Start fresh can be seen clearing it. */
    private val account = object : AccountRepository {
        var cleared = false
        override val account: StateFlow<AccountState> = MutableStateFlow(AccountState.SignedOut)
        override suspend fun signInWithGoogle(activityContext: android.content.Context) = SignInResult.Failed()
        override suspend fun signOut() = Unit
        override suspend fun deleteAccount(): DeleteResult = DeleteResult.Failed()
        override suspend fun clearOnPhone() { cleared = true }
    }

    @Before fun seed() = runBlocking {
        prefs.clearAll()
        files = tmp.newFolder("files")
        gate = RestoreGate(tmp.newFolder("no_backup")).apply { markRestored() }
        db.habitDao().insert(HabitEntity(title = "Exercise", iconKey = "run", proofType = ProofType.MANUAL, targetValue = 1, unit = "times", sortOrder = 0, createdAt = 0))
        db.habitDao().insert(HabitEntity(title = "Read", iconKey = "book", proofType = ProofType.MANUAL, targetValue = 1, unit = "times", sortOrder = 1, createdAt = 0))
        repeat(3) { db.galleryDao().insert(GalleryEntryEntity(formId = 1, unlockedDate = "2026-12-0${it + 1}", streakAtUnlock = 3)) }
        prefs.updateSettings { it.copy(onboardingDone = true) }
        prefs.updateSprig { it.copy(streakDays = 12) }
        File(files, "proof").apply { mkdirs() }.resolve("a.jpg").writeText("photo")
    }

    @After fun close() {
        vms.clear()
        db.close()
        runBlocking { prefs.clearAll() }
    }

    private fun show() {
        val vm = vms.create { RestoreViewModel(db.habitDao(), db.galleryDao(), prefs, gate, LocalDataWiper(db, prefs, account, files)) }
        rule.setContent { KeptTheme { RestoreScreen(onChosen = { chosen = it }, vm = vm) } }
        rule.waitUntil(5_000) { rule.onAllNodesWithTagExists("restore_found") }
    }

    private fun androidx.compose.ui.test.junit4.ComposeContentTestRule.onAllNodesWithTagExists(tag: String) =
        onAllNodes(hasTestTag(tag)).fetchSemanticsNodes().isNotEmpty()

    @Test fun it_says_welcome_back_and_what_it_found() {
        show()
        rule.onNodeWithText("Welcome back.").assertIsDisplayed()
        rule.onNodeWithText("KEPT was on this phone before, and Android brought back what you had.").assertIsDisplayed()
        rule.onNodeWithText("We found").assertIsDisplayed()
        rule.onNodeWithText("2 habits").assertIsDisplayed()
        rule.onNodeWithText("Exercise, Read").assertIsDisplayed()
        rule.onNodeWithText("12 day streak").assertIsDisplayed()
        rule.onNodeWithText("and 3 Sprigs in your collection").assertIsDisplayed()
        rule.onNodeWithText("Start fresh deletes these. You can't undo it.").assertIsDisplayed()
    }

    /** Start fresh is the ink primary, on top; Restore is the outline below it. */
    @Test fun start_fresh_is_the_primary_button() {
        show()
        val fresh = rule.onNodeWithTag("restore_start_fresh").assertIsDisplayed().fetchSemanticsNode().boundsInRoot
        val keep = rule.onNodeWithTag("restore_keep").assertIsDisplayed().fetchSemanticsNode().boundsInRoot
        assertTrue(fresh.bottom <= keep.top)
        rule.onNodeWithTag("restore_start_fresh").assert(hasText("Start fresh"))
        rule.onNodeWithTag("restore_keep").assert(hasText("Restore what I had"))
    }

    @Test fun start_fresh_deletes_everything_restored_and_opens_onboarding() {
        show()
        rule.onNodeWithTag("restore_start_fresh").performClick()
        rule.waitUntil(10_000) { rule.waitForIdle(); chosen != null }
        assertEquals(StartScreen.ONBOARDING, chosen)
        runBlocking {
            assertTrue(db.habitDao().active().isEmpty())
            assertEquals(0, db.galleryDao().count())
            assertEquals(0, prefs.currentSprig().streakDays)
            assertFalse(prefs.currentSettings().onboardingDone)
        }
        assertFalse(File(files, "proof").exists())
        assertTrue(account.cleared)
        assertFalse(gate.isPending())
    }

    @Test fun restore_keeps_the_data_and_opens_home() {
        show()
        rule.onNodeWithTag("restore_keep").performClick()
        rule.waitUntil(10_000) { rule.waitForIdle(); chosen != null }
        assertEquals(StartScreen.HOME, chosen)
        runBlocking {
            assertEquals(listOf("Exercise", "Read"), db.habitDao().active().map { it.title })
            assertEquals(3, db.galleryDao().count())
            assertEquals(12, prefs.currentSprig().streakDays)
        }
        assertTrue(File(files, "proof/a.jpg").exists())
        assertFalse(account.cleared)
        assertFalse(gate.isPending())
    }

    @Test fun nothing_is_chosen_until_a_button_is_tapped() {
        show()
        assertNull(chosen)
        assertTrue(gate.isPending())
    }
}
