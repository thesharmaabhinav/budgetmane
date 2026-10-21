package com.budgetmane.app.notify

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.yaml.snakeyaml.LoaderOptions
import org.yaml.snakeyaml.Yaml
import org.yaml.snakeyaml.constructor.SafeConstructor

/**
 * Runs the shared vector `test/fixtures/sender_normalisation.yaml` (AD-9, AD-13)
 * against the Kotlin `normalizeSender` port and the mirror match.
 */
class SenderVectorTest {
    private val vector: Map<String, Any?> by lazy {
        val path = System.getProperty("budgetmane.senderVector")
            ?: error("budgetmane.senderVector is not set (see android/app/build.gradle.kts)")
        val file = File(path)
        assertTrue("Shared vector missing at $path", file.isFile)
        @Suppress("UNCHECKED_CAST")
        Yaml(SafeConstructor(LoaderOptions())).load<Any>(file.readText()) as Map<String, Any?>
    }

    @Suppress("UNCHECKED_CAST")
    private val cases: List<Map<String, Any?>>
        get() = vector["cases"] as List<Map<String, Any?>>

    @Suppress("UNCHECKED_CAST")
    private val mirror: Set<String>
        get() = (vector["mirror"] as List<String>).toSet()

    @Test
    fun theVectorHasTheAd9Cases() {
        val inputs = cases.map { it["input"] }
        for (required in listOf(
            "HDFCBK", "VM-HDFCBK-T", "JM-SBIINB-S", "VM-123456-P", "vm-hdfcbk-p ",
            "+919876543210", "HDFCBKX", "AXHDFCBK1",
        )) {
            assertTrue("missing case $required", required in inputs)
        }
        for (case in cases) {
            assertTrue("bad kind in $case", case["kind"] in setOf("header", "title"))
        }
    }

    @Test
    fun normalizeAgreesWithEveryCase() {
        for (case in cases) {
            val input = case["input"] as String
            assertEquals("normalize(\"$input\")", case["key"], SenderKeys.normalize(input))
        }
    }

    @Test
    fun mirrorMatchAgreesWithEveryCase() {
        for (case in cases) {
            val input = case["input"] as String
            assertEquals("matches(\"$input\")", case["inMirror"], SenderKeys.matches(input, mirror))
        }
    }

    @Test
    fun anEmptyMirrorKeepsNothing() {
        for (case in cases) {
            assertEquals(false, SenderKeys.matches(case["input"] as String, emptySet()))
        }
    }
}
