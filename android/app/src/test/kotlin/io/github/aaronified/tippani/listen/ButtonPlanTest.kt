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

    @Test fun theReadersChoiceTakesTheCarsTwoSlotsAndTheRestGoToTheOverflow() {
        val plan = ButtonPlan.sessionWide("speed", "forward")
        assertEquals(PlayerSlot.BACK, slotOf(plan, PlayerButton.SPEED))
        assertEquals(PlayerSlot.FORWARD, slotOf(plan, PlayerButton.FORWARD))
        assertEquals(PlayerSlot.OVERFLOW, slotOf(plan, PlayerButton.BACK))
        assertEquals(PlayerSlot.OVERFLOW, slotOf(plan, PlayerButton.BOOKMARK))
    }

    @Test fun swappedChoicesSwapTheSlots() {
        val plan = ButtonPlan.sessionWide("bookmark", "back")
        assertEquals(PlayerSlot.BACK, slotOf(plan, PlayerButton.BOOKMARK))
        assertEquals(PlayerSlot.FORWARD, slotOf(plan, PlayerButton.BACK))
    }

    @Test fun anUnknownNameOrTheSameButtonTwiceFallsBackToTheDefaultPair() {
        assertEquals(ButtonPlan.sessionWide(), ButtonPlan.sessionWide("nonsense", "speed"))
        assertEquals(ButtonPlan.sessionWide(), ButtonPlan.sessionWide("speed", "speed"))
    }

    @Test fun everyChoiceStillPlacesEveryButtonOnce() {
        for (a in listOf("back", "forward", "speed", "bookmark")) for (b in listOf("back", "forward", "speed", "bookmark")) {
            val plan = ButtonPlan.sessionWide(a, b)
            assertEquals(4, plan.size)
            assertEquals(1, plan.count { it.slot == PlayerSlot.BACK })
            assertEquals(1, plan.count { it.slot == PlayerSlot.FORWARD })
        }
    }
}
