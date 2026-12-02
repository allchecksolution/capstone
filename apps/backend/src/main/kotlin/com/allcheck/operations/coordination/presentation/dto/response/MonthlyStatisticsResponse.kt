package com.allcheck.operations.coordination.presentation.dto.response

import io.swagger.v3.oas.annotations.media.Schema

data class MonthlyStatisticsResponse(
    @field:Schema(description = "Asia/Seoul 기준 YYYY-MM") val month: String,
    @field:Schema(description = "배정 시각 기준 배정 수") val assignments: Long,
    @field:Schema(description = "최초 보고서 저장 시각 기준 완료 수") val completed: Long,
    @field:Schema(description = "작업 취소 시각 기준 취소 수") val cancelled: Long,
    @field:Schema(description = "다섯 작업 유형별 완료 분포") val workTypes: List<WorkTypeDistribution>,
    @field:Schema(description = "선택 월에 완료한 작업의 최신 보고서 금액 합계(KRW), 원 단위 정수 문자열", example = "150000") val settlementTotalKrw: String,
)
