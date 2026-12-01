package com.allcheck.driver.presentation.dto.request.registration

import com.allcheck.driver.domain.vo.registration.WorkType
import com.allcheck.driver.presentation.dto.request.StrictDriverRequest
import io.swagger.v3.oas.annotations.media.Schema
import jakarta.validation.constraints.NotBlank
import jakarta.validation.constraints.NotNull
import jakarta.validation.constraints.Positive
import jakarta.validation.constraints.Size

@Schema(additionalProperties = Schema.AdditionalPropertiesValue.FALSE)
data class DriverDispatchProfileRequest(
    @field:Positive @field:Schema(description = "편집을 시작할 때 조회한 기사 정보 버전") val expectedVersion: Long,
    @field:Size(min = 1, max = 3) @field:Schema(description = "전문 분야") val specialties: List<@NotNull WorkType>,
    @field:Size(min = 1, max = 20) @field:Schema(description = "활동 지역") val activityRegions: List<
        @NotBlank
        @Size(max = 100)
        String,
        >,
) : StrictDriverRequest() {
    override fun toString(): String = "DriverDispatchProfileRequest(expectedVersion=$expectedVersion)"
}
