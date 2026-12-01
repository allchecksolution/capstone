package com.allcheck.driver.presentation.dto.response.registration

import io.swagger.v3.oas.annotations.media.Schema

data class DriverResidenceResponse(
    @field:Schema(description = "저장된 거주지 주소") val residence: String,
    @field:Schema(description = "기사 정보 버전") val version: Long,
) {
    override fun toString(): String = "DriverResidenceResponse(version=$version)"
}
