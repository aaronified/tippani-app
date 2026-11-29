package io.github.aaronified.tippani.listen

import org.junit.Assert.assertEquals
import org.junit.Test

class SpeedStepsTest {
    @Test
    fun theButtonStepsUpThroughTheListAndGoesRound() {
        assertEquals(1.25, SpeedSteps.next(1.0), 0.0)
        assertEquals(0.75, SpeedSteps.next(0.5), 0.0)
        assertEquals(0.5, SpeedSteps.next(3.0), 0.0)
        // a speed set by hand goes to the step above it
        assertEquals(1.5, SpeedSteps.next(1.35), 0.0)
        assertEquals(0.5, SpeedSteps.next(10.0), 0.0)
    }

    @Test
    fun aSpeedShowsAsTheNearestStep() {
        assertEquals(1.25, SpeedSteps.nearest(1.2), 0.0)
        assertEquals(1.0, SpeedSteps.nearest(1.0), 0.0)
        assertEquals(0.5, SpeedSteps.nearest(0.5), 0.0)
        assertEquals(3.0, SpeedSteps.nearest(9.0), 0.0)
        assertEquals(0.5, SpeedSteps.nearest(0.1), 0.0)
    }

    @Test
    fun theLabelHasNoTrailingZeros() {
        assertEquals("1x", SpeedSteps.label(1.0))
        assertEquals("1.25x", SpeedSteps.label(1.25))
        assertEquals("0.5x", SpeedSteps.label(0.5))
        assertEquals("0.75x", SpeedSteps.label(0.75))
        assertEquals("3x", SpeedSteps.label(3.0))
        assertEquals("1.35x", SpeedSteps.label(1.35))
    }

    @Test
    fun everyStepHasADrawableName() {
        // tool/gen_speed_icons.py names them ic_speed_<speed x 100, three digits>
        val names = SpeedSteps.ALL.map { "ic_speed_" + String.format("%03d", Math.round(it * 100).toInt()) }
        assertEquals(
            listOf("ic_speed_050", "ic_speed_075", "ic_speed_100", "ic_speed_125", "ic_speed_150", "ic_speed_175", "ic_speed_200", "ic_speed_250", "ic_speed_300"),
            names,
        )
    }
}
