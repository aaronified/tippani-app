package io.github.aaronified.tippani.listen

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ButtonPlanTest {
    private fun slotOf(plan: List<Placement>, b: PlayerButton) = plan.single { it.button == b }.slot

    @Test fun carGetsRewindAndBookmarkInItsTwoSlots() {
        val car = ButtonPlan.place(forCar = true)
        assertEquals(PlayerSlot.BACK, slotOf(car, PlayerButton.BACK))
        assertEquals(PlayerSlot.FORWARD, slotOf(car, PlayerButton.BOOKMARK))
    }

    @Test fun carPutsTheForwardJumpAndTheSpeedInTheOverflow() {
        val car = ButtonPlan.place(forCar = true)
        assertEquals(PlayerSlot.OVERFLOW, slotOf(car, PlayerButton.FORWARD))
        assertEquals(PlayerSlot.OVERFLOW, slotOf(car, PlayerButton.SPEED))
    }

    @Test fun phoneKeepsTheTwoJumpsInTheirSlotsAndTheRestInTheOverflow() {
        val phone = ButtonPlan.place(forCar = false)
        assertEquals(PlayerSlot.BACK, slotOf(phone, PlayerButton.BACK))
        assertEquals(PlayerSlot.FORWARD, slotOf(phone, PlayerButton.FORWARD))
        assertEquals(PlayerSlot.OVERFLOW, slotOf(phone, PlayerButton.SPEED))
        assertEquals(PlayerSlot.OVERFLOW, slotOf(phone, PlayerButton.BOOKMARK))
    }

    @Test fun everyButtonIsPlacedOnceAndNoSlotHoldsTwo() {
        for (forCar in listOf(true, false)) {
            val plan = ButtonPlan.place(forCar)
            assertEquals(PlayerButton.values().toSet(), plan.map { it.button }.toSet())
            assertEquals(4, plan.size)
            assertEquals(1, plan.count { it.slot == PlayerSlot.BACK })
            assertEquals(1, plan.count { it.slot == PlayerSlot.FORWARD })
        }
    }

    /// Android Auto reads the session-wide preferences only, so those are the car's layout.
    @Test fun theSessionWideLayoutIsTheCarsAndNotThePhones() {
        assertEquals(ButtonPlan.place(forCar = true), ButtonPlan.sessionWide())
        assertTrue(ButtonPlan.sessionWide() != ButtonPlan.place(forCar = false))
    }
}
