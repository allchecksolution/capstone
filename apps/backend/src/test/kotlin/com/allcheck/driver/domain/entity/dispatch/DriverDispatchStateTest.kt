package com.allcheck.driver.domain.entity.dispatch

import com.allcheck.driver.domain.vo.dispatch.LocationIssue
import com.allcheck.driver.domain.vo.dispatch.LocationReport
import com.allcheck.driver.domain.vo.dispatch.LocationUsability
import com.allcheck.driver.exception.DriverErrorCode
import com.allcheck.global.exception.BusinessException
import org.assertj.core.api.Assertions.assertThat
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.assertThrows
import java.time.Duration
import java.time.Instant

class DriverDispatchStateTest {
    private val now = Instant.parse("2026-12-02T02:00:00Z")
    private val validity = Duration.ofMinutes(5)
    private val state = DriverDispatchState(1L, now)

    @Test
    fun `허용 범위의 위치는 서버 접수 시각부터 유효하다`() {
        // when
        state.reportLocation(position(now.plusMillis(150)), now)

        // then
        assertThat(state.locationEventAt).isEqualTo(now)
        assertThat(state.usability(now, validity)).isEqualTo(LocationUsability.VALID)
        assertThat(state.usability(now.plus(validity), validity)).isEqualTo(LocationUsability.VALID)
        assertThat(state.usability(now.plus(validity).plusMillis(1), validity)).isEqualTo(LocationUsability.STALE)
    }

    @Test
    fun `미래 시각은 정확히 2초까지 허용하고 초과하면 거절한다`() {
        // when
        state.reportLocation(position(now.plusSeconds(2)), now)
        val error = assertThrows<BusinessException> {
            state.reportLocation(position(now.plusMillis(2_001)), now)
        }

        // then
        assertThat(state.locationEventAt).isEqualTo(now)
        assertThat(error.errorCode).isEqualTo(DriverErrorCode.LOCATION_TIMESTAMP_IN_FUTURE)
    }

    @Test
    fun `보정된 위치의 원본 시각보다 오래되거나 같은 보고는 위치를 변경하지 않는다`() {
        // given
        val reportedAt = now.plusMillis(150)
        state.reportLocation(position(reportedAt), now)

        // when
        val retriedAt = now.plusSeconds(1)
        state.reportLocation(LocationReport.Issue(LocationIssue.PERMISSION_DENIED, now.plusMillis(100)), retriedAt)
        state.reportLocation(LocationReport.Issue(LocationIssue.UNAVAILABLE, reportedAt), retriedAt)

        // then
        assertThat(state.locationEventAt).isEqualTo(now)
        assertThat(state.locationIssue).isNull()
        assertThat(state.longitude).isEqualTo(127.0)
    }

    private fun position(at: Instant) = LocationReport.Position(127.0, 37.5, 10.0, at)
}
