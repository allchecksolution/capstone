# ALLCHECK 발표 근거 매트릭스

저장소 기준은 `main`의 `597b10f`다. 로컬 검증은 `e332616`에서 실행했고 두 커밋 사이에 `fix-document.md`만 변경됐다. **로컬 실행**은 이번 독립 검증, **기존 기록**은 저장소에 남은 이전 결과, **코드**는 정적 확인이다. 테스트 코드만 확인한 경우 검증 상태에 명시했다. 명령·측정 조건·한계는 [프로젝트 분석](ALLCHECK_PROJECT_ANALYSIS.md) 7절을 참고한다.

| 주제 | 발표에 사용할 수 있는 주장 | 구현 상태 | 검증 상태 | 코드·설정 근거 | 문서·로그·실행 근거 | 주장 시 주의점 | 추가로 필요한 자료 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 대상과 업무 연결 | 관리자 접수를 기사 제안·작업·보고서로 이어 관리자가 결과를 확인한다. | 두 앱과 서버 연결 구현 | 로컬 위젯 및 구간별 기존 Android E2E | [관리자 경로][admin] · [기사 경로][driver] · [업무 API][opapi] | [FR-02][fr02] · [ACK-46][e2e46] · [보고서 왕복][e2ereport] | 단계별 검수 조건과 빌드가 다르다. | 동일 사례의 전 구간 캡처, 현장 업무 배경 |
| 관리자·기사 권한 | 관리자 비밀번호와 기사 카카오 인증 뒤 자체 세션을 관리하며, 승인·소유권에 따라 접근을 제어한다. | 구현 | 로컬 도메인 테스트, 기존 Android 로그인·승인 | [보안 정책][security] · [카카오 로그인][kakao] · [세션 갱신][session] · [업무 projection][oqueries] | [11월 29일 검수][e2e29] | 관리자 계정 관리는 부트스트랩 지정 여부에 따른다. | 최신 DB 통합 결과, 물리 기기 인증·탈퇴 |
| 사업자 가입 | OCR 후보는 사용자가 확인하고 사업자 진위는 백엔드가 국세청에 질의한다. | Android OCR 및 서버 검증 구현 | 로컬 OCR UI 대역 통과, 실사진 평가 미실행 | [ML Kit][drivernative] · [파서][dococr] · [가입 재검증][registerdriver] · [국세청 응답][nts] | [OCR 검수 제약][ocrlimit] · [사업자 검사 기록][ntsrecord] | 이름·날짜·번호 검증의 범위를 구분한다. 개발 진입에는 모의 검증이 있다. | 실제 Android 사진과 정답 필드, 일치·불일치 실요청 |
| Android 자동 녹음 수집 | Softphone 폴더의 파일을 Android에서 추적하고 파일별 전송 상태와 재시도를 유지한다. | 부분. Android 경로 구현 | 로컬 동기화 테스트, 물리 Softphone 왕복 미확인 | [수집기][collector] · [업로드 동기화][sync] | [수집 테스트][synctest] · [자동 수집 미검수][e2eremaining] | 자동 수집 범위는 사용자가 연결한 폴더다. | Android 실제 통화·수집·연속 업로드·재부팅 |
| 녹음 업로드 | 서명 URL로 직접 올리고 정합성 검증 뒤 최초 분석을 큐에 넣는다. | 구현 | 로컬 도메인 테스트, 기존 합성 WAV 실연동 | [예약·완료][recording] · [녹음 완료 트랜잭션][rectx] | [WAV 검수][e2e29] | 접수당 원본 1개. 기기 자동 전송의 모든 예외가 검수된 것은 아니다. | 만료 갱신·중복·중단 복구 실기기 결과 |
| 전사 및 원문 | 체크섬과 WAV를 검사하고 CLOVA Speech 전사를 DB에 원문으로 보존한다. | 구현 | 로컬 pytest와 기존 합성 WAV 결과 | [서명 GET·검증][download] · [CLOVA Speech][clova] · [전사 저장][atx] | [WAV 검증][sttfftest] · [합성 WAV][e2eai] | 외부 공급자 추론. 합성 음원 사례만으로 실통화 정확도를 산출할 수 없다. | 동의된 상담 표본과 CER/WER |
| 구조화 | GPT-5.4가 상담의 작업 유형·증상·주소·방문 희망을 구조화하고 누락 필드를 반환한다. | 구현 | 로컬 공급자 대역, 기존 합성 WAV 결과 | [프롬프트·Structured Outputs][consult] · [스키마][aischema] | [추론 연동 테스트][aitest] · [합성 WAV][e2eai] | 자체 학습·실제 필드 정확도·신뢰도 점수를 뒷받침하는 근거가 없다. | 라벨 데이터, 유형별 F1, 필드 일치율·환각률 |
| 검토·실패 경계 | 원문과 AI 초안, 관리자 확정값을 분리하고 관리자 검토 뒤 의뢰를 등록한다. | 구현 | 로컬 위젯·도메인·AI 테스트, 기존 성공 경로 | [접수 상태][reception] · [분석 실행권][atx] · [결과 조회][rquery] | [DB 예외 테스트 코드][atest] · [기존 분석 검수][e2eai] | 현재 DB 통합과 실제 공급자 장애는 이번에 재실행하지 않았다. | STT 실패 및 구조화 실패 후 수동 확정 E2E |
| 지오코딩 | 주소가 단일 완전 일치 건물이어야 등록에 사용하며 조회 실패에서 확정 접수를 보존한다. | 구현 | 기존 장애·수정 이후 스테이징 기록 | [SGIS][sgis] · [등록 흐름][oservice] · [공간 변환][spatial] | [SGIS 변경 기록][sgisfix] · [ACK-45][e2e45] | 샘플 주소의 응답과 실제 주소 성공률을 구분한다. | 지역·주소 유형별 실패율과 처리 시간 |
| 후보 자격과 반경 | 대기·전문 분야·행정구역·최신 위치·미완료 작업 여부를 적용하고 빈 후보일 때 10/30/50 km를 탐색한다. | 구현 | 로컬 배차 도메인·위젯, 기존 10 km 자동 배차 | [위치·기사 자격][driverstate] · [검색][search] · [반경][round] | [경계 테스트 코드][otest] · [ACK-46][e2e46] | 모의 위치 한 기사 사례. 이동시간 최적화·ML 배차 근거가 없다. | 실기기 GPS·경계 도시/지역·여러 기사 |
| 동시 수락·멱등성 | 재전송과 수락 경합을 명령 영수증, DB 잠금·제약 및 현재 상태 재확인으로 제어한다. | 구현 | 로컬 도메인 검증. 경합 통합 테스트 코드는 확인 | [수락][otx] · [영수증][commands] · [부분 인덱스][opdb] · [작업 점유][workdb] | [동시 요청 테스트 코드][otest] · [기존 단일 수락][e2e46] | 이번 로컬 테스트는 DB 경합을 포함하지 않는다. | 격리 PostGIS 통합, 동시 요청·복수 인스턴스 실측 |
| 비동기 운영 작업 | 후보 검색과 푸시에는 영속 작업과 실행권이 있으며 실패 종류에 따라 제한적으로 재시도한다. | 구현 | 코드 확인. DB 회복·만료 테스트 존재 | [큐 선점][taskrepo] · [실행·회복][otasks] · [작업 제약][taskdb] | [지연 응답·중복 선점 테스트][otest] | 외부 메시지까지 정확히 한 번 전달한다는 근거가 없다. | 장애 주입, 재시도 및 중복 관측 |
| Android 알림 | FCM 제공자 접수, 기사 앱 수신, 제안 열람을 구분한다. | 구현. 관리자 수정 APK의 실제 알림 탭 확인 | 로컬 위젯, 기존 Android FCM·ADB | [FCM 전송][fcm] · [앱 알림][push] · [수신·열람 API][opapi] | [ACK-46][e2e46] · [앱 종료 후 복구][e2edec] · [관리자 실제 FCM 재검증][adminpush] | OS 표시와 인증 후 서버 기록의 시점이 다르다. ADB 재현과 실제 FCM은 별개 시나리오다. | 토큰 자동 복구, OS 알림 묶음, iOS |
| 푸시 미수신 분류 | 후보 없음·등록 기기 없음·공급자 실패·기기 미수신을 구분해 조사할 수 있다. | 제안·기기·발송 작업의 상태 저장 | 기존 스테이징 DB·로그 조사 | [기기별 작업 생성][otasks] · [전달 처리][oworker] | [12월 1일 추가 조사][pushreport] | 조사 사례의 제안 3건은 등록 기기 0건으로 제공자 발송 단계에 도달하지 않았다. | 제보 알림 종류·계정, APK 플래그·권한·등록 후 재검증 |
| 재방문·취소 | 기사 재방문 예정일을 등록·변경·미정으로 관리하고 취소 시 관리자 재배차·취소 절차를 연다. | 구현 | 로컬 전이·위젯, 기존 Android 왕복 | [작업 상태][work] · [업무 트랜잭션][otx] · [기사 작업 UI][workui] | [재방문·취소 검수][e2e46] | 상태 갱신과 기기별 자동 알림은 각각의 검수 범위다. | 복수 기사·연속 재배차 시나리오 |
| 사진·보고서 마감 | 업로드 검증된 전후 사진과 보고서, 작업·의뢰 완료 상태를 연결한다. | 구현 | 로컬 위젯 재시도 및 기존 합성 사진 E2E | [보고서 트랜잭션][reporttx] · [사진 저장소][photos] · [제출 UI][workui] | [보고서 왕복][e2ereport] · [사진 회귀][fltest] | 상용 환경의 업로드 성공률과 소요 시간은 미측정이다. | 실기기 촬영, 통신 단절·대량 파일·권한 오류 |
| 보고서 변경·집계 | 관리자 수정 사유·수정자·변경 전후 값을 보존하고 최신 작업비를 집계한다. | 구현. 모든 필터·내보내기 연동 범위 일부 남음 | 기존 DB·UI 대조, 로컬 위젯 | [보고서 수정][report] · [집계 SQL][dashquery] · [대시보드][dashboard] | [보고서 E2E][e2ereport] · [30일 검수][e2estats] | 검수 합성 데이터의 건수와 비용이다. | 운영 표본, 월 경계·복합 필터 및 내보내기 |
| 채팅 | 1:1 메시지와 읽음 위치를 저장하고 WebSocket 또는 FCM과 REST 복구를 조합한다. | 구현 | 로컬 위젯, 기존 WSS·채팅 왕복. DB 통합 코드는 확인 | [메시지][chat] · [전달][chatdelivery] · [소켓][socket] | [11월 29일 왕복][e2e29] · [통합 테스트][chattest] | 다중 인스턴스·오프라인 모든 조건의 검수 범위는 미확인이다. | 다중 인스턴스·장시간 단절·연속 페이지 복구 |
| 아키텍처 | 업무 서버는 모듈러 모놀리스이고 AI는 별도 HTTP 서비스다. | 구현 | 로컬 모듈 경계 테스트 통과 | [빌드][build] · [모듈 테스트][moduleTest] · [스테이징 Compose][compose] | [아키텍처 규칙][arch] | Modulith·JPA 기능과 프로젝트 업무 규칙을 구분한다. | 모듈 및 의존 관계 도식의 발표 범위 |
| 체계적 배포 | GitHub Actions에서 검사한 이미지를 다이제스트로 EC2에 배포하고 readiness·실패 복구를 확인한다. | 구성 확인 | 해당 시점 스테이징 배포 기록 있음 | [CD][cd] · [SSM][ssm] · [배포 스크립트][deploy] | [기존 스테이징 리비전][e2e46] | 조사 당시 스테이징은 `f9a475d`였다. main 병합 후 해당 리비전의 배포, production과 DB 역마이그레이션은 미확인이다. | 기준 SHA·digest, 최근 배포와 복구 성공 증거 |
| 인프라·접근 | EC2 Compose와 PostgreSQL·EBS, 비공개 S3, FCM WIF를 구성한다. | Terraform·Compose에 선언 | 코드 및 기존 스테이징 기록 | [AWS 자원][tfapp] · [S3][s3] · [FCM WIF][wif] · [스테이징 Compose][compose] | [Terraform 가이드][tfguide] · [기존 스테이징][e2e46] | 설정 기준 토폴로지다. SaaS 제공 지역·운영 백업을 확인한 것은 아니다. | 실제 자원 인벤토리·로그·경보·백업/복구 기록 |
| 자동 검증 | 기준 커밋에 대해 로컬 백엔드 도메인·모듈, Flutter 공유, AI API, 정적 명세 검사를 수행했다. | 테스트 구현 | 로컬 백엔드 231, Flutter 135, AI 124, 명세 검사 2,163 통과 | [모듈 테스트][moduleTest] · [Flutter][fltest] · [AI][aitest] · [명세 검사][contracts] | [실행 명령·범위](ALLCHECK_PROJECT_ANALYSIS.md#이번-분석에서-실행한-검증) | PostgreSQL 통합과 모바일 기기 E2E는 이번 로컬 실행에서 제외됐다. | 이 커밋의 전수 CI 결과·기기 회귀 |
| 기대효과·독창성 | 검토 시간이 줄고 배정 충돌과 현장 증빙 누락을 관리하기 쉬워질 가능성을 평가할 수 있다. | 관련 설계 구현 | 추론. 현장 정량 결과와 외부 비교 미확인 | [접수][reception] · [배정][otx] · [보고서][reporttx] | [비기능 요구사항][nfr] · [효과 평가 제안](ALLCHECK_PROJECT_ANALYSIS.md#4-ai-및-데이터-처리-분석) | 가설이다. 시장 최초·절감률·정확도·사용량 수치를 제시할 근거가 없다. | 수작업 기준선·라벨 평가·현장 피드백·비교 사례 |

<!-- 저장소 근거 링크 -->
[admin]: ../../apps/frontend/shared/lib/src/admin.dart#L7
[adminpush]: ../../fix-document.md?plain=1#L321
[aischema]: ../../apps/ai/app/analysis_schemas.py#L51
[aitest]: ../../apps/ai/tests/test_ai_pipeline.py#L40
[arch]: ../../apps/backend/docs/architecture.md?plain=1#L33
[atest]: ../../apps/backend/src/test/kotlin/com/allcheck/reception/application/analysis/ReceptionAnalysisExecutionTest.kt#L109
[atx]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/application/analysis/ReceptionAnalysisTransactions.kt#L52
[build]: ../../apps/backend/build.gradle.kts#L3
[cd]: ../../.github/workflows/deploy.yml#L3
[chat]: ../../apps/backend/src/main/kotlin/com/allcheck/chat/application/ChatService.kt#L64
[chatdelivery]: ../../apps/backend/src/main/kotlin/com/allcheck/chat/application/ChatEventDelivery.kt#L64
[chattest]: ../../apps/backend/src/test/kotlin/com/allcheck/chat/ChatIntegrationTest.kt#L130
[clova]: ../../apps/ai/app/transcribe.py#L320
[collector]: ../../apps/frontend/admin/android/app/src/main/kotlin/kr/allcheck/flutter/admin/RecordingCollector.kt#L25
[commands]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsCommands.kt#L30
[compose]: ../../infra/compose/app-data.docker-compose.yml#L2
[consult]: ../../apps/ai/app/consultation.py#L22
[contracts]: ../../scripts/validate-api-contracts.py#L1
[dashboard]: ../../apps/backend/src/main/kotlin/com/allcheck/dashboard/presentation/api/DashboardApi.kt#L38
[dashquery]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/infrastructure/query/OperationsDashboardQueries.kt#L23
[deploy]: ../../infra/scripts/deploy.sh#L41
[dococr]: ../../apps/frontend/shared/lib/src/business_document.dart#L6
[download]: ../../apps/ai/app/transcribe.py#L187
[driver]: ../../apps/frontend/shared/lib/src/driver.dart#L1
[drivernative]: ../../apps/frontend/driver/android/app/src/main/kotlin/kr/allcheck/flutter/driver/MainActivity.kt#L40
[driverstate]: ../../apps/backend/src/main/kotlin/com/allcheck/driver/application/dispatch/DriverDispatchStateService.kt#L29
[e2e29]: ../../fix-document.md?plain=1#L158
[e2e45]: ../../fix-document.md?plain=1#L261
[e2e46]: ../../fix-document.md?plain=1#L277
[e2eai]: ../../fix-document.md?plain=1#L299
[e2edec]: ../../fix-document.md?plain=1#L290
[e2eremaining]: ../../fix-document.md?plain=1#L64
[e2ereport]: ../../fix-document.md?plain=1#L250
[e2estats]: ../../fix-document.md?plain=1#L298
[fcm]: ../../apps/backend/src/main/kotlin/com/allcheck/global/notification/FcmClient.kt#L30
[fltest]: ../../apps/frontend/shared/test/dispatch_chat_flow_test.dart#L199
[fr02]: ../../docs/requirements/functional-requirements/fr-02-call-recording-collection-and-stt-transcription.md?plain=1#L7
[kakao]: ../../apps/backend/src/main/kotlin/com/allcheck/identity/application/login/KakaoLoginService.kt#L15
[moduleTest]: ../../apps/backend/src/test/kotlin/com/allcheck/ModularityTests.kt#L27
[nfr]: ../../docs/requirements/non-functional-requirements/non-functional-requirements.md?plain=1#L7
[nts]: ../../apps/backend/src/main/kotlin/com/allcheck/driver/infrastructure/registration/NtsBusinessClient.kt#L16
[ntsrecord]: ../../fix-document.md?plain=1#L143
[ocrlimit]: ../../apps/frontend/BACKEND-INTEGRATION.md?plain=1#L203
[opapi]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/presentation/api/OperationsApi.kt#L63
[opdb]: ../../apps/backend/src/main/resources/db/migration/V18__create_operations_aggregates.sql#L4
[oqueries]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsQueries.kt#L53
[oservice]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsService.kt#L21
[otasks]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsTaskTransactions.kt#L49
[otest]: ../../apps/backend/src/test/kotlin/com/allcheck/operations/OperationsIntegrationTest.kt#L173
[otx]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsTransactions.kt#L45
[oworker]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsWorker.kt#L80
[photos]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/work/infrastructure/storage/WorkPhotoStorage.kt#L17
[push]: ../../apps/frontend/shared/lib/src/push.dart#L58
[pushreport]: ../../fix-document.md?plain=1#L313
[reception]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/domain/entity/Reception.kt#L206
[recording]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/application/recording/ReceptionRecordingService.kt#L28
[rectx]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/application/recording/ReceptionRecordingTransactions.kt#L74
[registerdriver]: ../../apps/backend/src/main/kotlin/com/allcheck/driver/application/registration/DriverRegistrationService.kt#L21
[report]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/work/application/ReportService.kt#L33
[reporttx]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsReportTransactions.kt#L22
[round]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/dispatch/domain/entity/DispatchRound.kt#L47
[rquery]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/application/review/ReceptionQueryService.kt#L43
[s3]: ../../infra/terraform/s3/main.tf#L1
[search]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsTaskTransactions.kt#L68
[security]: ../../apps/backend/src/main/kotlin/com/allcheck/global/security/SecurityConfig.kt#L35
[session]: ../../apps/backend/src/main/kotlin/com/allcheck/identity/application/session/SessionLifecycleService.kt#L36
[sgis]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/infrastructure/geo/SgisGeocoder.kt#L52
[sgisfix]: ../../fix-document.md?plain=1#L232
[socket]: ../../apps/backend/src/main/kotlin/com/allcheck/chat/presentation/socket/ChatSocketHandler.kt#L28
[spatial]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/infrastructure/geo/OperationsSpatial.kt#L13
[ssm]: ../../.github/scripts/send-application-deployment.sh#L1
[sttfftest]: ../../apps/ai/tests/test_transcribe.py#L429
[sync]: ../../apps/frontend/shared/lib/src/recording_collection.dart#L74
[synctest]: ../../apps/frontend/shared/test/recording_collection_test.dart#L132
[taskdb]: ../../apps/backend/src/main/resources/db/migration/V19__persist_operations_commands_and_tasks.sql#L1
[taskrepo]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/infrastructure/repository/OperationsRepositories.kt#L19
[tfapp]: ../../infra/terraform/application/main.tf#L10
[tfguide]: ../../infra/terraform/README.md?plain=1#L27
[wif]: ../../infra/terraform/fcm/wif.tf#L26
[work]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/work/domain/entity/WorkOrder.kt#L71
[workdb]: ../../apps/backend/src/main/resources/db/migration/V14__create_work_orders.sql#L10
[workui]: ../../apps/frontend/shared/lib/src/work_actions.dart#L142
