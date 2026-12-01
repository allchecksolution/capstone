package com.allcheck.driver.presentation.dto.request.registration

import com.allcheck.driver.presentation.dto.request.StrictDriverRequest
import io.swagger.v3.oas.annotations.media.Schema
import jakarta.validation.constraints.NotBlank
import jakarta.validation.constraints.Size

data class DriverResidenceRequest(
    @field:NotBlank @field:Size(max = 200) @field:Schema(description = "기사 거주지 주소") val residence: String,
) : StrictDriverRequest() {
    override fun toString(): String = "DriverResidenceRequest"
}
