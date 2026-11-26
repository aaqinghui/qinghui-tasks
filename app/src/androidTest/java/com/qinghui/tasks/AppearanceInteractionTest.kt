package com.qinghui.tasks

import androidx.compose.ui.input.key.Key
import androidx.compose.ui.test.assertIsFocused
import android.view.KeyEvent
import androidx.test.platform.app.InstrumentationRegistry
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.isDisplayed
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.google.gson.JsonParser
import com.qinghui.tasks.appearance.AppearanceCatalog
import com.qinghui.tasks.appearance.AppearanceCodec
import com.qinghui.tasks.appearance.AppearanceConfig
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class AppearanceInteractionTest {
    @get:Rule val compose = createAndroidComposeRule<MainActivity>()

    private lateinit var preferences: AppPreferences
    private lateinit var previous: AppSettings

    @Before
    fun startFromCalm() {
        preferences = AppPreferences(compose.activity)
        previous = runBlocking { preferences.settings.first() }
        runBlocking { preferences.applyAppearance(AppearanceConfig(), previous.textSize, previous.dynamicColor) }
        compose.waitForIdle()
    }

    @After
    fun restorePreferences() {
        if (::previous.isInitialized) runBlocking {
            preferences.applyAppearance(previous.appearance.copy(mode = previous.themeMode, brand = previous.themePalette),
                previous.textSize, previous.dynamicColor)
            preferences.applyAppearance(previous.appearance, previous.textSize, previous.dynamicColor)
        }
    }

    @Test
    fun readsLegacyRulesOnAndroid() {
        val codec = AppearanceCodec(AppearanceCatalog.get(compose.activity))
        val legacy = codec.read(":root { --qh-button-radius: 20px; --qh-list-divider: inset; }")
        assertEquals(20, legacy.style(null, "button").radius)
        assertEquals("inset", legacy.global.layout["divider"])
    }

    @Test
    fun importsLayoutOnlyRejectsBrokenRuleAndExportsWithoutDeviceColors() {
        openAppearance()
        val list = compose.onNodeWithTag("appearance-list")
        list.performScrollToNode(hasText("主题规则"))
        compose.onNodeWithText("主题规则").performClick()
        list.performScrollToNode(hasTestTag("appearance-rules"))
        val rules = compose.onNodeWithTag("appearance-rules")
        rules.performScrollTo().performTextReplacement("""{"version":2,"preset":"compact"}""")
        compose.onNodeWithText("导入到草稿").performScrollTo().performSemanticsAction(SemanticsActions.OnClick)
        compose.onNodeWithTag("appearance-feedback").assertTextContains("规则已载入草稿。")
        compose.onNodeWithText("预览草稿").performClick()
        compose.onNodeWithTag("appearance-preview").assertIsDisplayed()
        compose.onNodeWithContentDescription("返回编辑外观").performClick()
        assertEquals("calm", readSettings().appearance.preset)

        compose.onNodeWithText("应用", substring = false).performClick()
        compose.waitUntil(5_000) { readSettings().appearance.preset == "compact" }
        assertNull(readSettings().appearance.mode)
        assertNull(readSettings().appearance.brand)
        assertEquals(previous.themeMode, readSettings().themeMode)
        assertEquals(previous.themePalette, readSettings().themePalette)

        list.performScrollToNode(hasTestTag("appearance-rules"))
        rules.performScrollTo().performTextReplacement("""{"version":3,"preset":"calm"}""")
        compose.onNodeWithText("导入到草稿").performScrollTo().performSemanticsAction(SemanticsActions.OnClick)
        compose.onNodeWithTag("appearance-feedback").assertTextContains("主题版本须为 2。")
        assertEquals("compact", readSettings().appearance.preset)

        compose.onNodeWithText("导出草稿").performScrollTo().performSemanticsAction(SemanticsActions.OnClick)
        compose.onNodeWithTag("appearance-feedback").assertTextContains("已生成草稿规则，可以复制。")
        val exported = rules.fetchSemanticsNode().config[SemanticsProperties.EditableText].text
        val json = JsonParser.parseString(exported).asJsonObject
        assertEquals("compact", json["preset"].asString)
        assertEquals(setOf("version", "preset"), json.keySet())
    }

    @Test
    fun appliesPageOverrideToAlreadyVisitedMatrixAndRestoresAfterRecreation() {
        compose.onNodeWithTag("nav-Matrix").performClick()
        compose.onNodeWithTag("matrix-board").assertIsDisplayed()
        compose.onNodeWithTag("nav-Calendar").performClick()
        val scoped = AppearanceConfig().editLayer("matrix") { layer ->
            layer.copy(layout = mapOf("matrix" to "sections"))
        }
        runBlocking { preferences.applyAppearance(scoped, previous.textSize, previous.dynamicColor) }
        compose.onNodeWithTag("nav-Matrix").performClick()
        compose.onNodeWithTag("matrix-board-sections").assertIsDisplayed()

        compose.activityRule.scenario.recreate()
        compose.onNodeWithTag("nav-Matrix").performClick()
        compose.onNodeWithTag("matrix-board-sections").assertIsDisplayed()
        assertEquals("calm", readSettings().appearance.preset)

        runBlocking { preferences.applyAppearance(AppearanceConfig(), previous.textSize, previous.dynamicColor) }
        compose.waitUntil(5_000) { compose.onNodeWithTag("matrix-board").isDisplayed() }
    }

    @Test
    fun inlineSearchUsesItsOwnPageOverrideInBothScopes() {
        compose.onNodeWithTag("nav-Matrix").performClick()
        compose.onNode(hasContentDescription("搜索任务") and hasAnyAncestor(hasTestTag("main-page-Matrix"))).performClick()
        val input = compose.onNodeWithTag("header-search-input")
        val scope = compose.onNodeWithText("当前范围")
        fun shareRow(): Boolean {
            val field = input.fetchSemanticsNode().boundsInRoot
            return scope.fetchSemanticsNode().boundsInRoot.center.y in field.top..field.bottom
        }
        assertEquals(false, shareRow())
        val appearance = AppearanceConfig().editLayer("search") { layer ->
            layer.copy(layout = mapOf("search" to "inline"))
        }
        runBlocking { preferences.applyAppearance(appearance, previous.textSize, previous.dynamicColor) }
        compose.waitUntil(5_000) { shareRow() }
        input.performTextReplacement("保持输入")
        scope.performClick()
        input.assertTextContains("保持输入")
        assertEquals(true, shareRow())
        compose.onNodeWithTag("nav-Matrix").assertIsDisplayed()
    }

    @Test
    fun profileShowsSettingsGridAndDirectAppearanceOptions() {
        compose.onNodeWithTag("nav-Profile").performClick()
        compose.onNodeWithText("月视图显示").assertIsDisplayed()
        compose.onNodeWithText("外观").performClick()
        compose.onNodeWithText("紧凑布局").assertDoesNotExist()
        compose.onNodeWithText("深色").performClick().assertIsSelected()
        compose.onNodeWithText("大号").performClick().assertIsSelected()
        compose.onNodeWithText("海松青").performClick().assertIsSelected()
        compose.onNodeWithText("应用").assertDoesNotExist()
        compose.waitUntil(5_000) { readSettings().themePalette == ThemePalette.Ocean }
        assertEquals(ThemeMode.Dark, readSettings().themeMode)
        assertEquals(AppTextSize.Large, readSettings().textSize)
        compose.onNodeWithContentDescription("返回").performClick()
        compose.onNodeWithTag("nav-Profile").assertIsSelected()
        compose.onNodeWithText("底栏页面").assertIsDisplayed()
    }

    @Test
    fun changingBasicAppearanceLeavesImportedLayoutInDraftUntilApplied() {
        openAppearance()
        val list = compose.onNodeWithTag("appearance-list")
        list.performScrollToNode(hasText("主题规则"))
        compose.onNodeWithText("主题规则").performClick()
        list.performScrollToNode(hasTestTag("appearance-rules"))
        compose.onNodeWithTag("appearance-rules").performTextReplacement("""{"version":2,"preset":"compact"}""")
        compose.onNodeWithText("导入到草稿").performScrollTo().performSemanticsAction(SemanticsActions.OnClick)
        list.performScrollToNode(hasText("深色"))
        compose.onNodeWithText("深色").performSemanticsAction(SemanticsActions.OnClick)
        compose.waitUntil(5_000) { readSettings().themeMode == ThemeMode.Dark }
        assertEquals("calm", readSettings().appearance.preset)
        compose.onNodeWithContentDescription("返回").performClick()
        assertEquals("calm", readSettings().appearance.preset)
        assertEquals(ThemeMode.Dark, readSettings().themeMode)
    }

    private fun readSettings(): AppSettings = runBlocking { preferences.settings.first() }

    @Test
    fun backingOutOfAppearanceRestoresKeyboardFocusToItsShortcut() {
        compose.onNodeWithContentDescription("打开清单导航").performClick()
        compose.onNodeWithText("设置").performScrollTo().performClick()
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_TAB)
        compose.waitForIdle()
        val shortcut = compose.onNodeWithText("外观")
        shortcut.performSemanticsAction(SemanticsActions.RequestFocus)
        shortcut.assertIsFocused()
        shortcut.performKeyInput { pressKey(Key.Enter) }
        compose.onNodeWithTag("appearance-list").assertIsDisplayed()
        compose.runOnIdle { compose.activity.onBackPressedDispatcher.onBackPressed() }
        shortcut.assertIsFocused()
    }

    private fun openAppearance() {
        compose.onNodeWithContentDescription("打开清单导航").performClick()
        compose.onNodeWithText("设置", substring = false).performScrollTo().performClick()
        compose.onNodeWithText("外观", substring = false).performScrollTo().performClick()
    }
}
