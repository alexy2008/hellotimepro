package pro.hellotime.android

import kotlinx.serialization.json.Json
import org.junit.Assert.*
import org.junit.Test
import pro.hellotime.android.data.*
import pro.hellotime.android.util.*
import java.time.Instant

class ContractTests {
    @Test fun atLeastSixtySecondsIsStrict() {
        val now = Instant.parse("2026-12-03T10:00:00Z")
        assertFalse(validOpening(now.plusSeconds(60), now))
        assertTrue(validOpening(now.plusSeconds(60).plusNanos(1), now))
    }

    @Test fun utcCalendarYearsAreInclusiveAndClampLeapDay() {
        val now = Instant.parse("2028-02-29T23:16:12Z")
        val limit = Instant.parse("2038-02-28T23:16:12Z")
        assertEquals(limit, latestOpening(now))
        assertTrue(validOpening(limit, now))
        assertFalse(validOpening(limit.plusNanos(1), now))
    }

    @Test fun endOfYearUsesUtcCalendar() {
        val now = Instant.parse("2027-01-01T00:01:00Z")
        assertEquals(Instant.parse("2037-01-01T00:01:00Z"), latestOpening(now))
    }

    @Test fun pastedCodeIgnoresSpacingAndLimitsToEightAsciiCharacters() {
        assertEquals("ABCA12BC", "aBc-a12bc90".capsuleCode())
        assertEquals("A2", "胶Ａaß2 ß".capsuleCode())
    }

    @Test fun supplementaryCharactersCountOnceAndSurrogatePairsStayIntact() {
        val value = "a𠀋😀Z"
        assertEquals(4, value.codePointLength())
        assertEquals("a𠀋😀", value.limitedTo(3))
        assertTrue("𠀋_猫".validNickname())
        assertFalse("😀_猫".validNickname())
        assertFalse("单".validNickname())
        assertFalse("猫".repeat(21).validNickname())
    }

    @Test fun plazaStatsDecodeNullOpeningTimes() {
        val result = Json.decodeFromString<Envelope<PlazaStats>>(
            """{"success":true,"data":{"counts":{"all":0,"opened":0,"unopened":0},"farthestOpenAt":null,"nextOpenAt":null},"message":null,"errorCode":null}""",
        ).data!!
        assertEquals(0, result.counts["all"])
        assertNull(result.nextOpenAt)
        assertNull(result.farthestOpenAt)
    }

    @Test fun personalStatsDecodeAllCounts() {
        val result = Json.decodeFromString<MyStats>(
            """{"created":4,"opened":1,"unopened":3,"inPlaza":2,"favoritesReceived":9,"favoritesGiven":7}""",
        )
        assertEquals(MyStats(4, 1, 3, 2, 9, 7), result)
    }

    @Test fun draftCanRecoverItsInstantAndVisibility() {
        val draft = CreateDraft("标题", "正文", "2027-04-03T04:05:00Z", false)
        assertEquals(draft, Json.decodeFromString<CreateDraft>(Json.encodeToString(draft)))
    }
}
