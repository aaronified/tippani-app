package io.github.aaronified.tippani.listen

import org.junit.Assert.assertEquals
import org.junit.Test

class PosterSizeTest {
    @Test fun aLargeCoverIsDecodedAtAPowerOfTwoThatLeavesItAtLeastTheLimit() {
        assertEquals(1, PosterSize.sampleSize(400, 600))
        assertEquals(1, PosterSize.sampleSize(512, 512))
        assertEquals(2, PosterSize.sampleSize(1024, 1536))
        assertEquals(4, PosterSize.sampleSize(2048, 3072))
        assertEquals(8, PosterSize.sampleSize(4096, 4096))
    }

    @Test fun theLongSideIsFittedToTheLimitAndTheShapeIsKept() {
        assertEquals(341 to 512, PosterSize.fit(1000, 1500))
        assertEquals(512 to 341, PosterSize.fit(1500, 1000))
        assertEquals(512 to 512, PosterSize.fit(2000, 2000))
    }

    @Test fun aSmallCoverIsNeverEnlarged() {
        assertEquals(300 to 450, PosterSize.fit(300, 450))
        assertEquals(512 to 512, PosterSize.fit(512, 512))
    }

    @Test fun anEmptySizeIsLeftAlone() {
        assertEquals(0 to 0, PosterSize.fit(0, 0))
        assertEquals(1, PosterSize.sampleSize(0, 0))
    }

    @Test fun aThinStripStillKeepsAtLeastOnePixel() {
        val (w, h) = PosterSize.fit(10_000, 3)
        assertEquals(512, w)
        assertEquals(1, h)
    }

    @Test fun onlyAPlainBookIdIsAPosterAddress() {
        assertEquals(true, PosterId.valid("li_8f2c1d"))
        assertEquals(true, PosterId.valid("3f2a-91b7"))
        assertEquals(false, PosterId.valid(""))
        assertEquals(false, PosterId.valid("../files/secret"))
        assertEquals(false, PosterId.valid("a/b"))
        assertEquals(false, PosterId.valid("a b"))
        assertEquals(false, PosterId.valid("x".repeat(81)))
    }
}
