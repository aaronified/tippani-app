package io.github.aaronified.tippani

import org.junit.Assert.assertEquals
import org.junit.Test

/// The rule of [KeyboardInsets] (#433). What Android and Flutter do with the request cannot be run on the JVM.
class KeyboardInsetsTest {
    private val ime = 8
    private val bars = 1 or 2
    private val later = ArrayList<Runnable>()
    private var requests = 0
    private val keyboard = KeyboardInsets(ime, { later.add(it) }, { requests++ })

    private fun runPosted() {
        val now = ArrayList(later)
        later.clear()
        now.forEach { it.run() }
    }

    @Test
    fun theInsetsAreAskedForAfterAKeyboardAnimationAndNotDuringIt() {
        keyboard.animationEnded(ime)
        // Flutter's own view has not heard of the end yet, and will send its old insets when it does.
        assertEquals(0, requests)
        runPosted()
        assertEquals(1, requests)
    }

    @Test
    fun aKeyboardThatMovesWithTheBarsCounts() {
        keyboard.animationEnded(ime or bars)
        runPosted()
        assertEquals(1, requests)
    }

    @Test
    fun anAnimationWithoutTheKeyboardIsLeftAlone() {
        keyboard.animationEnded(bars)
        runPosted()
        assertEquals(0, requests)
    }

    @Test
    fun comingBackToTheAppAsksToo() {
        keyboard.cameBack()
        runPosted()
        assertEquals(1, requests)
    }
}
