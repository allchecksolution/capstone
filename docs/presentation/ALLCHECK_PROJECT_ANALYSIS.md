# ALLCHECK 프로젝트 분석

저장소 기준은 ACK-46이 병합된 `main`의 `597b10f`다. 로컬 테스트는 E2E 검수 세션과 분리한 복제본의 `e332616`에서 실행했다. 두 커밋의 차이는 `fix-document.md`뿐이다. 푸시 미수신 조사와 관리자 실제 FCM 재검증은 병합된 기록을 반영했다. 발표의 평가 배점은 기술성 40, 독창성 30, 기대효과 30이다. 아래 근거는 발표 본편의 기여 선정과 Appendix의 기술 설명에 사용할 수 있다. 주장별 증거는 [근거 매트릭스](ALLCHECK_EVIDENCE_MATRIX.md)에 정리했다.

| 표시 | 의미 |
| --- | --- |
| 코드 | 기준 커밋의 코드·설정으로 구현 경로를 확인했다. |
| 로컬 실행 | 이번 분석에서 독립 환경으로 실행해 결과를 확인했다. |
| 기존 기록 | 저장소의 문서·Git 이력이 보고한 결과다. 해당 환경에는 이번에 접속하지 않았다. |
| 추론 | 코드 구조를 바탕으로 해석한 업무 효과 또는 설계 의도다. |
| 범위 밖·미구현 | 현재 코드에 해당 단계가 없거나 제품 범위·연동 결정이 남아 있다. |
| 미확인·미측정 | 현재 자료로 실환경 동작·표본·성과 등을 확정할 수 없다. |

## 1. 프로젝트 전체 요약

ALLCHECK는 전화로 접수한 설비 작업을 관리자 검토, 기사 배차, 현장 진행, 사진 보고 및 마감까지 연결한다. 요구사항은 전화 상담 정보의 구조화, 기사 위치·가용성에 따른 자동 배차, 진행·작업 이력 조회를 업무 목표로 제시한다. 개발 배경을 입증할 현장 인터뷰, 도입 전 배차 방식과 소요 시간, 기록 누락 사례의 빈도, 실제 사용자 수는 **사용자 확인 필요**다. [상담 수집 FR-02][fr02] · [구조화 FR-03][fr03] · [배차 등록 FR-05][fr05] · [이력·통계 FR-16][fr16]

**코드**에서 Flutter 관리자·기사 앱은 공용 패키지를 통해 Spring Boot API와 통신한다. 접수 파이프라인은 FastAPI를 통해 CLOVA Speech와 OpenAI를 사용한다. 배차는 기사 상태, 업무 유형, 행정구역, 위치와 PostGIS 거리 조건을 사용하는 규칙 기반 로직이다. 업무 상태는 PostgreSQL에, 녹음과 작업 사진은 S3에 저장한다. [앱 구성][flutter] · [백엔드 빌드][build] · [분석 워커][aworker] · [후보 검색][search] · [스테이징 Compose][compose]

```mermaid
flowchart LR
    Admin["Flutter 관리자 앱"] -->|접수·검토·의뢰·보고서| Backend["Spring Boot 업무 API"]
    Driver["Flutter 기사 앱"] -->|가입·위치·제안·작업| Backend
    Admin -->|서명 URL로 녹음 업로드·재생| S3["비공개 S3"]
    Driver -->|서명 URL로 작업 사진 업로드| S3
    Backend -->|상태·이력·후보 거리| DB["PostgreSQL + PostGIS"]
    Backend -->|서명·객체 검증| S3
    Backend -->|전사·상담 구조화 요청| AI["FastAPI"]
    Backend -->|FCM HTTP v1| Push["Firebase Cloud Messaging"]
    Push --> Admin
    Push --> Driver
```

## 2. 사용자와 핵심 업무 흐름

| 사용자 | 구현된 주요 역할과 앱 연결점 |
| --- | --- |
| 고객 | 전화로 증상·주소·방문 희망을 전달하는 업무 당사자. 분석 범위에 별도 고객 앱·고객 로그인은 없다. [FR-02][fr02] · [앱 실행 구성][frontdoc] |
| 관리자 | 아이디·비밀번호 로그인, 접수 생성·녹음 첨부·검토 확정, 의뢰 등록, 배차와 후속 조치, 기사 가입 승인·반려, 채팅, 보고서 조회와 업무 통계. 계정 관리는 서버가 부트스트랩 지정 여부로 제한한다. `MASTER`와 `SUB`는 관리자 역할이며 부트스트랩 지정은 별도다. [관리자 화면][admin] · [접수 확정][reception] · [관리자 계정 정책][adminpolicy] · [부트스트랩 검사][adminaccount] |
| 기사 | 카카오 로그인, 사업자 확인·가입 신청·심사 후 업무 이용, 대기·휴식 및 위치 갱신, 본인 제안 수락·거절, 작업·재방문·취소, 현장 사진과 보고서 제출, 채팅과 본인 이력. [기사 등록][registerdriver] · [가용 상태 API][driverstate] · [작업 API][opapi] · [기사 화면][driver] |
| 시스템 | 비동기 분석과 후보 검색, 기기별 푸시, 제안 만료와 후속 조치를 처리한다. 권한과 현재 상태를 서버에서 다시 적용한다. [분석 선점][atx] · [배차 작업][otasks] · [업무 트랜잭션][otx] |

1. 관리자가 접수를 열고 WAV를 붙이거나 상담 정보를 수동 작성한다. 분석이 끝나면 원문과 초안을 조회하고 연락처 등 필수값을 검토해 확정한다. 확정은 접수의 상태 변화이고, 의뢰 등록은 별도 명령이다. [녹음 서비스][recording] · [접수 확정·등록][reception] · [관리자 화면][receptionui]
2. 의뢰 등록 시 확정본으로 현장 좌표를 조회한다. 서버가 접수 버전을 재검증한 뒤 의뢰·첫 회차·검색 작업을 저장한다. 기사 앱으로 제안을 보내고, 수락한 기사의 작업을 생성한 뒤 다른 제안의 응답을 닫는다. [등록 서비스][oservice] · [업무 트랜잭션][otx] · [회차 수락][dispatch]
3. 기사 작업은 `NOT_STARTED → EN_ROUTE → ARRIVED → IN_PROGRESS`로 진행하며 필요하면 `REVISIT_REQUIRED`로 전환하고 예정일을 정하거나 미정으로 둘 수 있다. 기사 취소 또는 회차 결론에 따라 의뢰가 `FOLLOW_UP_REQUIRED`로 이동하고, 관리자가 재배차 또는 의뢰 취소를 결정한다. [작업 상태][work] · [후속 조치][otx] · [배차 작업][otasks]
4. 작업 전후 사진을 업로드하고 보고서를 제출하면 작업과 의뢰가 함께 완료된다. 관리자는 보고서와 작업 이력을 조회하고 서버에 저장된 수정 이력을 볼 수 있다. 관리자·기사 채팅은 별도 업무 경로로 사용할 수 있다. [보고서 완료][reporttx] · [보고서 원본·수정 이력][report] · [채팅][chat]

```mermaid
flowchart TD
    A["관리자: 상담 초안·녹음"] --> B["관리자: 원문·추출값 검토 및 확정"]
    B --> C["관리자: 의뢰 등록"]
    C --> D["서버: 기사 후보 검색·제안"]
    D -->|수락| E["기사: 배정 작업 진행"]
    E -->|재방문| H["기사: 예정일 등록·변경·미정"]
    H --> E
    E -->|사진·보고서 제출| F["서버: 작업·의뢰 완료"]
    F --> G["관리자: 보고서·작업 이력 조회"]
    D -->|후보 없음·전송 실패·미수락| I["관리자: 후속 조치"]
    E -->|기사 취소| I
    I -->|재배차| D
    I -->|의뢰 취소| J["서버: 의뢰 취소"]
```

## 3. 구현 범위와 기능별 상태

여기서 구현 완료는 기준 커밋에 해당 경로가 연결되어 있음을 뜻한다. 기기·공급자·예외별 검수 범위는 7절에 있다.

| 기능 | 구현 상태와 코드·문서 대조 |
| --- | --- |
| 로그인·가입·심사 | **구현**. 관리자 서버 로그인, 기사 카카오 로그인·가입, 국세청 진위 검증 및 관리자 심사를 연결한다. 개발 세션의 가짜 통과 경로가 따로 있다. 부분 입력 일치와 운영 사업자 진위는 별도 검수 조건이다. [앱 구성][flutter] · [가입 제출][registerdriver] · [사업자 검수 기록][ntsrecord] |
| 상담 녹음 | **수동 경로 구현, 자동 경로 부분 검증**. FR-02의 자동 확보는 Android 관리자 앱이 사용자가 지정한 Softphone 폴더를 읽는 구현이다. 직접 통화 녹음, iOS 자동 수집, 실기기·재부팅·연속 자동 분석의 전체 검증 범위는 제한적이다. [FR-02][fr02] · [수집기][collector] · [현재 미검수 목록][e2eremaining] |
| STT·구조화·확정 | **구현**. 최초 분석의 전사·원문 저장·구조화·적용, 관리자 검토와 수동 확정 경로가 있다. 접수당 녹음 한 개로, 녹음 교체나 사용자 요청에 의한 재분석 흐름은 현재 MVP 범위 밖이다. 분석 시도별 서버 조회는 있다. [녹음 완료][recording] · [분석 실행][aservice] · [분석 상세 조회][rquery] · [업무 명세][br] |
| 후보 검색·작업·후속 처리 | **구현**. 대기와 위치를 이용해 자동 배차하고 수락·거절·만료, 재방문·취소·재배차를 처리한다. 수동 후보 지정과 이력·검색 필터의 전체 앱 노출은 범위 확인 대상이다. [후보 검색][search] · [후속 조치][otx] · [연동 범위 기록][e2escope] |
| 사진·보고서 | **구현**. 단계별 사진 검증, 기사 보고서 제출, 관리자 수정 서버 API와 이력이 있다. 서버 보고서 임시 저장은 요구 결정 대상이다. 앱 외부에서 작성 중인 선택 사진이 지속된다고 가정할 수 없다. [기사 제출 UI][workui] · [보고서 서버][reporttx] · [연동 범위 기록][e2escope] |
| 채팅·푸시 | **기본 경로 구현, 전 이벤트 검증은 부분**. REST·WebSocket·FCM을 사용하고 접속·기기 상태에 따라 경로가 달라진다. 분석 성공과 배차의 Android 사례가 있으며, 실패 알림·기사 심사 등 이벤트별 권한·OS 상태는 추가 검수 대상이다. [채팅 전달][chatdelivery] · [앱 수신 처리][push] · [검수 체크리스트][e2eremaining] |
| 대시보드·내보내기·프로필 | **부분 구현**. 서버에서 의뢰 목록·상세·필터·통계를 제공하고 기본 화면이 이를 조회한다. 요구사항의 전체 필터 UI와 실제 조회 결과를 사용한 CSV/XLSX 내보내기는 근거가 부족하다. 프로필·장비·정산 정보 변경의 서버 계약도 확인 대상이다. [FR-16][fr16] · [대시보드 API][dashboard] · [관리자 화면][admin] · [연동 범위 기록][e2escope] |

루트 README에는 개요·스택·아키텍처 항목의 자리표시자가 남아 있다. 사용자 앱 README의 92개 통과 기록과 ACK-22 미연동 표는 당시 개발 단계의 기록이다. 현재 기능은 연결 분기와 서버 구현, ACK-45/46의 후속 검수로 판단했다. `docs/api/openapi.yaml`은 백엔드 지침이 예비 명세로 규정한다. 문서상의 미래 범위는 현재 동작과 별도로 읽어야 한다. [루트 README][rootdoc] · [프론트 README][frontdoc] · [과거 연동 표][oldfront] · [백엔드 지침][beagents]

## 4. AI 및 데이터 처리 분석

### 상담 파이프라인

| 단계 | 현재 코드와 업무 연결 |
| --- | --- |
| 확보 | 관리자 수동 선택 또는 Android Storage Access Framework 폴더 선택. WorkManager 수집기는 기존 파일 포함 정책과 파일 안정성 검사, 소스 식별자를 적용한다. Flutter `RecordingSynchronizer`는 로컬 저널의 계정·파일별 처리 상태와 재시도 시각을 사용해 업로드한다. Android 수집 읽기 상한은 64 MiB이며 AI 서버의 크기·재생시간 한도는 별도 설정이다. [수집기][collector] · [동기화][sync] · [STT 한도][stt] |
| 저장·검증 | 앱에서 예약한 서명 PUT으로 S3에 저장한다. 완료 API가 소유권과 객체 크기·형식·체크섬을 확인하고 분석 요청을 생성한다. 상대 날짜 해석 기준은 최초 업로드 검증 시각이다. 파일명 규칙으로 추출한 연락처 후보는 별도 저장하고 관리자가 수정할 수 있다. [녹음 API 서비스][recording] · [녹음 완료 트랜잭션][rectx] · [WAV 파일명 규칙][wav] |
| STT | FastAPI가 허용된 S3 호스트·경로의 만료 전 서명 URL만 받아 바이트 수와 SHA-256을 검증한다. 임시 파일의 WAV 헤더, 길이, 첫 오디오 스트림 디코딩을 ffprobe/ffmpeg로 검사한다. 검증한 WAV 원본을 CLOVA Speech 장문 동기 업로드로 전송한다. 언어 `ko-KR`, 전체 텍스트, 화자 분리·단어 정렬 비활성 설정이다. [STT 입력·검증][download] · [CLOVA 호출][clova] |
| 전사 원문 | 공백뿐인 결과는 백엔드에서 실패 처리한다. 정상 원문은 PostgreSQL `ReceptionTranscript`로 저장한다. 공급자 출력의 NUL·UTF-8 검증은 AI 서비스에서 수행한다. 원문 보관 이후 구조화 요청이 실패해도 저장된 원문을 조회할 수 있다. [CLOVA 응답][clova] · [전사 저장][atx] · [원문 마이그레이션][transcriptdb] · [실행 서비스][aservice] |
| 구조화 추론 | `gpt-5.4`를 OpenAI Responses API로 호출한다. 입력은 전사문과 `referenceTime`, `Asia/Seoul`이다. 엄격한 JSON Schema, 5개 작업 유형, 문자열 길이와 시간 순서를 검증한다. 모호하거나 근거 없는 필드는 `null`로 받고 응답에서 생략한다. 필수 초안 필드의 누락은 `missingFields`에 기록한다. 정확한 시간이 없는 표현의 임의 변환 금지 등은 프롬프트 정책이다. [프롬프트·호출·후처리][consult] · [입출력 스키마][aischema] |
| 적용·확정 | 분석 ID·녹음 ID·접수 ID와 버전을 검증하며 AI 원본과 관리자 최종값을 구분한다. 편집된 값은 우선 유지한다. 연락처는 모델 출력 스키마에서 제외되며 관리자 입력 또는 파일명 후보를 사용한다. 관리자 확정 후 의뢰를 등록해야 결과가 배차에 반영된다. [AI HTTP 클라이언트][aiclient] · [접수 적용·검토][reception] · [관리자 자동 채움][autofill] · [의뢰 등록][otx] |

```mermaid
flowchart LR
    A["관리자 WAV 선택 또는 Android 폴더 수집"] --> B["S3 서명 PUT과 서버 업로드 검증"]
    B --> C["DB 분석 요청과 워커 선점"]
    C --> D["FastAPI 서명 GET·체크섬·WAV 검사"]
    D --> E["CLOVA Speech 전사"]
    E --> F["백엔드 PostgreSQL에 전사 원문 저장"]
    F --> G["FastAPI → GPT-5.4 구조화"]
    G --> H["백엔드 AI 초안 반영"]
    H --> I["관리자 검토·확정"]
    D -->|실패| X["단계별 실패 기록·수동 검토"]
    G -->|실패| X
    X --> I
```

**오류와 낮은 확실성.** 전사, 원문 저장, 구조화, 결과 적용은 단계별로 기록한다. 분석 워커는 DB에 기한과 실행 소유권을 남기고 늦은 결과를 거부한다. 분석 중 재시작 시 만료 처리를 하며 해당 시도를 자동으로 재실행하지 않는다. 알림은 별도 이벤트·전달 작업이다. 모델의 정량 신뢰도 점수나 자동 승인 임계값은 확인되지 않았다. 누락 필드, 실패 표시, 원문 확인 및 수동 편집이 운영상의 제어 장치다. 모델 입력에는 STT 원문 전체가 들어가므로 연락처를 출력에서 제외하는 규칙과 외부 전송 전 원문 비식별화는 별개다. 공급자 보관 정책, 동의, 삭제 주기는 사용자 확인이 필요하다. [분석 상태 관리][atx] · [기존 실패 테스트][atest] · [API 오류 매핑][aiapi] · [OpenAI 호출][consult]

**OCR 경로.** 기사 앱 Android는 촬영 또는 사진 선택 후 Google ML Kit의 사전학습 한국어 텍스트 인식기를 기기에서 호출한다. 앱이 사업자등록번호·대표자·개업일 등 후보를 규칙으로 파싱하고 사용자가 선택한 값만 반영한다. 최종 제출 시 백엔드는 국세청 API로 검증한다. OCR 실패·취소 때 수동 입력이 가능하다. iOS의 동등한 한국어 인식과 실제 촬영 정확도는 미확인이다. [네이티브 OCR][drivernative] · [필드 파싱][dococr] · [확인 UI][ocrscreen] · [국세청 검증][nts] · [기기 검수 제약][ocrlimit]

**학습·평가.** 상담의 STT와 LLM은 외부 서비스 추론, OCR은 앱에서 사전학습 인식기를 실행하는 구현이다. 저장소에는 자체 학습·파인튜닝 데이터 및 훈련 코드, 상담 라벨 평가 세트, OCR 실사진 라벨 평가 세트, 공급자 응답 품질 벤치마크가 확인되지 않았다. 현재 테스트는 합성 WAV·전사문·모의 응답을 사용해 API 계약과 단계 실패, 스키마, 누락, 시간 경계, 사람의 확인 경로를 검증한다. 기존 약 11초 합성 WAV의 스테이징 실행은 처리 가능성을 보여 주는 사례다. STT CER/WER, 작업 유형 분류 성능, 주소·시간 정확도, 편집률, 처리 지연 분포, 비용은 **미측정**이다. [AI 체인 테스트][aitest] · [전사 테스트][stttest] · [기존 스테이징 분석][e2eai]

**추가 평가 제안.** 제공 동의와 보관 범위를 정한 후 비식별 상담을 업무 유형, 음질, 주소·시간 모호성, 복수 작업 요청으로 층화하고 전사·필드 정답과 누락 정답을 독립 검토로 확정한다. 한국어 전사는 띄어쓰기 정규화 정책을 고정해 CER과 WER을, 구조화는 필드 정규화 일치율·유형별 precision/recall/F1·누락 오탐률·근거 없는 추출률을 본다. 정답 전사를 넣은 구조화와 실제 STT를 넣은 전체 흐름을 따로 측정하면 오류가 발생한 단계를 추적할 수 있다. 같은 접수 업무를 수동 작성과 초안 검토로 비교해 관리자 편집 건수·확정 시간·실패율을 기록하고, WAV 길이와 모델/프롬프트 버전을 함께 보존한다. OCR은 실제 촬영 조건을 나누고 주요 필드 일치율과 수동 보정 비율을 측정한다.

## 5. 백엔드 아키텍처와 핵심 구현

Java 21, Kotlin, Spring Boot 4.1.2/MVC, Spring Data JPA, Spring Security, Spring Modulith, Flyway, PostgreSQL/PostGIS, AWS SDK, Gradle Kotlin DSL을 사용한다. 서버의 업무 모듈은 단일 Spring 애플리케이션에 올라간다. 코드는 도메인별 패키지와 Presentation/Application/Domain/Infrastructure 책임을 구분하고 공개 모듈 API로 의존한다. AI는 HTTP로 연결되는 독립 FastAPI 런타임이다. Spring의 트랜잭션, 보안 필터, 스케줄링, 저장소 기능 위에 프로젝트가 상태 전이, 후보 자격, 멱등성, 작업 선점 및 외부 장애 시의 업무 처리를 정의한다. 모듈 경계 일부는 `ModularityTests`에서 실행 검증했다. [백엔드 빌드][build] · [아키텍처 지침][arch] · [업무 모듈 검증][moduleTest]

| 모듈 | 데이터·책임과 주요 의존 |
| --- | --- |
| `identity` | 관리자·기사 계정, 로그인, 세션, 기기 바인딩. JWT 필터와 다른 업무 모듈에 세션·기기·계정 공개 계약을 제공한다. [세션 서비스][session] · [JWT 인증][jwt] |
| `driver` | 기사 가입·심사·상태·서비스 지역/전문 분야와 위치. 계정 상태는 identity와 동기화하고 operations에는 배차용 공개 API를 제공한다. [기사 등록][registerdriver] · [기사 배차 자격][driverstate] |
| `reception` | 접수, 녹음, 전사 원문, 최초 AI 시도, 검토와 확정본. 파일과 AI 연동 및 분석 통지 작업을 소유하고 operations에 확정본을 제공한다. [접수 집합체][reception] · [확정본 API][rops] · [분석 알림][rpush] |
| `operations` | `request` 의뢰·후속 결정, `dispatch` 회차·제안, `work` 작업·보고서·사진, `coordination` REST와 트랜잭션을 조정한다. reception 확정본·driver 자격·identity 기기 계약과 연결한다. [업무 서비스][oservice] · [등록·수락][otx] · [기사 어댑터][driveradapter] |
| `dashboard`, `chat` | Dashboard는 operations의 조회 모델·집계 데이터를 사용한다. Chat은 관리자와 기사 단위 대화, 메시지, 읽음 커서, 전달 이벤트를 관리하고 계정·기사 상태를 확인한다. [대시보드 서비스][dashservice] · [대시보드 SQL][dashquery] · [채팅 서비스][chat] |
| `global` | 보안 필터, 예외 응답, DB 기반 요청 제한, S3 및 FCM 전송 등 공통 기술 코드. [보안 설정][security] · [요청 제한][limits] · [FCM 클라이언트][fcm] |

### 주요 데이터와 상태

| 데이터 | 생명주기와 연결 |
| --- | --- |
| 접수·녹음·분석 | 접수 `DRAFT → CONFIRMED`, 의뢰 등록 전에는 검토를 다시 열 수 있다. 녹음 업로드 완료가 분석 `PENDING → PROCESSING`을 시작하고 성공·실패·폐기로 닫힌다. 진행 중인 최초 분석은 검토 확정을 막는다. [접수 상태][reception] · [녹음-분석 연결][rectx] · [분석 상태 열거형][asstatus] |
| 의뢰·회차·제안 | 의뢰 `OPEN → ACCEPTED → COMPLETED`, 예외 분기 `FOLLOW_UP_REQUIRED → OPEN/CANCELLED`. 회차는 `SEARCHING → OFFERING → ASSIGNED` 또는 후보 없음·실패·미수락·종료다. 제안은 `PENDING`에서 수락·거절·만료·응답 종료로 전환한다. [업무 상태 열거형][optypes] · [회차 처리][dispatch] |
| 작업·사진·보고서 | 수락된 제안과 기사를 작업에 연결한다. 보고서는 검증 완료된 사진 ID, 최초 제출 내용 및 최신 내용·버전을 가진다. 관리자 수정 이력이 작업 완료 사실과 별도로 쌓인다. [작업 상태][work] · [보고서 모델][reportentity] · [보고서 수정][report] |

### 대표 업무의 정합성

- **의뢰 등록.** `OperationsService.register`는 확정 접수를 읽고 SGIS로 주소를 조회한다. 주소가 단일 완전 일치 건물일 때만 좌표를 사용하고 UTM-K를 PostGIS로 변환한다. 외부 호출 뒤 트랜잭션 안에서 접수 잠금과 버전을 재확인해 의뢰·접수 연결·회차·검색 행을 함께 저장한다. 좌표 실패에서 의뢰를 만들지 않는 경로가 있다. [SGIS][sgis] · [공간 계산][spatial] · [등록 서비스][oservice] · [트랜잭션][otx] · [통합 테스트 설계][otest]
- **검색·제안·수락.** 승인·대기·전문 분야·서비스 지역에 맞는 기사 가운데 유효 위치와 거리, 현재 작업 점유와 취소 기사 제외를 적용한다. 후보가 없을 때 반경은 10 → 30 → 50 km로 확대된다. 검색 장애는 별도 재시도·실패 경로다. 기본 위치 유효 기간은 5분, 제안 응답 창은 생성 후 1분이며 설정값이다. 후보마다 제안을 생성하고 첫 유효 수락 때 회차를 닫는다. 수락 트랜잭션이 의뢰와 기사 잠금 이후 소유권·회차·거리·위치 유효성·점유·만료를 다시 검증한다. [검색][search] · [반경 정책][round] · [기본값 설정][basecfg] · [수락][otx] · [응답 마감][dispatch]
- **동시성·중복 방지.** 업무 명령은 행위자·명령·범위·멱등성 키로 저장한 영수증과 요청 해시를 비교한다. 같은 요청은 첫 성공 결과를 반환하고, 같은 키에 다른 내용은 충돌 처리한다. PostgreSQL 트랜잭션 advisory lock, 의뢰 행 잠금, 전이 시 기대 버전과 JPA 영속 버전, 부분 유니크 인덱스로 보호한다. DB는 한 접수의 의뢰, 회차당 수락 제안, 의뢰의 활성 회차와 기사의 미완료 작업의 중복을 제약한다. [명령 영수증][commands] · [의뢰 잠금][otx] · [업무 테이블·제약][opdb] · [기사 점유 제약][workdb] · [비동기 작업·영수증 테이블][taskdb]
- **작업·보고서.** 기사가 현재 담당 작업에 대해 전후 각각 3~5장 사진을 검증 완료한 뒤 제출한다. 서버는 보고서 저장, 작업 `WORK_DONE`, 의뢰 `COMPLETED`를 같은 트랜잭션에 묶는다. 관리자 수정은 최초 제출과 사진 참조를 유지하며 사유·수정자·시각·변경 전후 값을 기록한다. [작업 상태][work] · [완료·수정 트랜잭션][reporttx] · [보고서 서비스][report] · [사진 저장소][photos]
- **비동기 전달.** 운영 작업 큐는 DB의 `FOR UPDATE SKIP LOCKED`로 선점하고 실행 토큰·만료·시도 횟수를 보존한다. 외부 작업 후 현재 실행권과 의뢰 상태를 재검증한다. 제안 FCM은 고우선 Android 데이터 메시지와 남은 TTL을 사용한다. 제공자 접수, 기기 `received`, 상세 `viewed`는 다른 사실이다. 일시 실패 재시도를 제한하고, `UNREGISTERED`에서는 해당 바인딩을 철회한다. 외부 제공자가 메시지를 받았지만 완료 저장 전에 중단되는 경우의 중복 수신 가능성은 남는다. [큐 선점][taskrepo] · [작업 종료·회복][otasks] · [푸시 실행][oworker] · [FCM 분류][fcm] · [수신·열람][push]
- **채팅.** 메시지·멱등 키와 전달 이벤트를 함께 저장한다. 접속 중 WebSocket으로 알리고, 대상 연결이 없으면 기기 푸시로 이어진다. 앱은 ID 기반 재조회와 중복 제거로 누락을 보완한다. 서버는 기사 본인 범위와 인증 세션을 확인하고 읽음 커서를 유지한다. 다중 인스턴스 WebSocket 전달과 실기기 단절·오프라인 복구는 별도 확인 범위다. [채팅 트랜잭션][chat] · [소켓 세션][socket] · [전달 워커][chatdelivery] · [채팅 앱 복구][fltest]

### 인증·인가 및 외부 연동

관리자는 비밀번호 해시, 기사는 카카오 액세스 토큰 검증으로 인증한다. 백엔드는 자체 JWT 액세스 토큰과 갱신 토큰을 발급하며 요청마다 DB의 활성 세션/계정을 확인한다. 갱신 때 토큰을 회전하고 재사용·로그아웃을 처리한다. URL 권한과 리소스 소유권을 조합해 관리자 접수, 기사 본인의 제안·작업, 관리자 계정 관리 범위를 구분한다. 수락 전 제안 조회와 수락 후 작업 데이터는 다른 projection을 사용한다. 가입 제출 시 국세청 API가 사업자번호·개업일·대표자명 일치와 계속사업 여부를 검사한다. 사업자 검증 장애와 정보 불일치를 구분한다. [관리자 로그인][adminlogin] · [카카오 로그인][kakao] · [세션 회전][session] · [권한 필터][security] · [업무 조회][oqueries] · [가입 검증][nts]

## 6. 인프라 및 배포 구성

**코드·설정**에서 스테이징 Terraform은 AWS VPC·공개 서브넷·인터넷 게이트웨이·보안 그룹, AL2023 EC2, Elastic IP, 암호화된 gp3 EBS, SSM/Secrets Manager 및 GitHub OIDC 배포 역할을 정의한다. EC2 Compose는 Nginx Proxy Manager(NPM)와 Backend·AI·PostgreSQL/PostGIS를 띄우며 NPM과 DB 데이터를 EBS에 둔다. DB는 Compose 내부 연결이고 NPM의 관리 포트는 루프백에 바인딩한다. S3는 별도 Terraform 루트로 공개 접근 차단과 서버 측 암호화·접두사별 IAM 권한을 정의한다. FCM 설정에는 GCP 발송 서비스 계정과 AWS 역할을 잇는 Workload Identity Federation이 있다. [EC2·네트워크·EBS][tfapp] · [IAM과 배포 역할][tfi] · [엣지][edge] · [Compose][compose] · [S3][s3] · [S3 IAM][s3iam] · [FCM WIF][wif]

```mermaid
flowchart LR
    Apps["관리자·기사 앱"] -->|HTTPS·WSS| Edge["EC2: Nginx Proxy Manager"]
    Edge --> Backend["EC2: Spring Boot"]
    Backend -->|내부 HTTP| AI["EC2: FastAPI"]
    Backend --> DB["EC2: PostgreSQL·PostGIS"]
    DB --> EBS["EBS 영속 볼륨"]
    Edge --> EBS
    Backend --> S3["S3 비공개 녹음·사진"]
    AI -->|서명 GET| S3
    Backend --> EX["카카오·국세청·SGIS·FCM"]
    AI --> ML["CLOVA Speech·OpenAI"]
    CI["GitHub Actions"] --> GHCR["GHCR 이미지"]
    GHCR -->|다이제스트로 pull| Backend
    GHCR -->|다이제스트로 pull| AI
    CI -->|OIDC → SSM| Deploy["EC2 배포 스크립트"]
    Secrets["AWS Secrets Manager"] --> Deploy
    Deploy --> Backend
    Deploy --> AI
```

| 항목 | 실행·배포 및 운영 구성 |
| --- | --- |
| 모바일 | Flutter에서 공용 UI와 관리자·기사 진입점을 Android/iOS로 빌드한다. `API_BASE_URL`은 서버 주소, `ALLCHECK_PUSH_ENABLED`는 푸시 구성, `ALLCHECK_DEV_ACCESS`·`ALLCHECK_TEMP_REVIEW_ACCESS`는 개발 진입을 제어한다. 개발 진입과 서버 연결 경로가 공존하므로, 검수한 빌드의 플래그 값을 확인해야 실제 서버 연동인지 판단할 수 있다. Android APK는 기존 기록에서 수동 빌드·설치했고 앱스토어 자동 배포의 근거는 없다. [앱 설정][flutter] · [앱 빌드 안내][frontdoc] · [빌드 검수 기록][e2e46] |
| 로컬·운영 프로필 | 로컬 Compose는 PostGIS 컨테이너, 백엔드와 AI 선택 프로필을 제공한다. Spring `local`은 로컬 데이터소스·Swagger, `prod`는 주입 데이터소스·Actuator·ECS JSON 로그를 사용한다. staging Compose도 Spring `prod` 프로필을 사용한다. FastAPI는 Python 3.13.9/uv 잠금 의존성과 FFmpeg를 포함한 비루트 Docker 런타임이다. [로컬 Compose][localcompose] · [Spring local][localcfg] · [Spring prod][prodcfg] · [AI Dockerfile][aidocker] |
| 설정 역할 | `SPRING_DATASOURCE_*`는 DB 연결, `JWT_SECRET`은 토큰 서명키, `S3_*`와 버킷 설정은 객체 권한·업로드 검증, `FCM_*`와 Google ADC/WIF는 푸시 전송에 사용한다. `RECEPTION_AI_*`·`RECEPTION_WORKER_*`·`OPERATIONS_WORKER_*`는 외부 호출과 워커 활성화·실행 예산을 설정한다. `AI_INTERNAL_API_KEY`는 서비스 간 인증, `CLOVA_SPEECH_*`·`OPENAI_API_KEY`는 모델 공급자 설정이다. GitHub 변수의 ARN은 배포 스크립트가 런타임 설정을 읽을 위치다. [백엔드 설정][basecfg] · [AI 설정 설명][aidoc] · [배포 워크플로][cd] |
| CI | 변경 경로에 따라 Backend와 AI 검사를 실행하고 공통 Gate가 결과를 종합한다. Backend는 Java 21·PostGIS로 `ktlintCheck test bootJar`, AI는 잠금 설치와 pytest를 수행한다. 협업 규칙 검사는 별도다. 현재 Application CI 경로에 Flutter 자동 검사는 없다. [공통 게이트][ci] · [백엔드 CI][beci] · [AI CI][aici] |
| CD | main의 대상 코드·배포 파일 변경이 서비스별 재검사·이미지 스모크·GHCR 게시와 staging 배포를 트리거한다. 수동 deploy는 환경과 대상, SHA·manifest digest를 지정한다. AWS OIDC/SSM으로 EC2에 전달하고 스크립트가 이미지 리비전과 readiness를 확인한다. 실패하면 이전 성공 상태로 컨테이너를 되돌리는 경로가 있다. 가동 중 DB 마이그레이션을 역변환하는 보장은 확인되지 않았다. [CD 트리거·배포][cd] · [SSM 스크립트][ssm] · [헬스·복구][deploy] |
| 관측 | PostgreSQL `pg_isready`, Backend Actuator readiness의 DB 검사, AI `/health`, Docker 로컬 로그, 백엔드 ECS JSON이 설정돼 있다. 공개 readiness 검사는 URL 변수가 있을 때 실행한다. AI health 응답은 프로세스 확인이며 외부 AI 공급자 성공을 측정하지 않는다. 중앙 로그 수집·알람·SLO·백업 복구 훈련·무중단 구성을 확인할 자료는 없다. [Compose][compose] · [로그 설정][prodcfg] · [AI health][aiapi] · [공개 확인 조건][cdreadiness] |

**기존 기록**에는 2026-11-30 스테이징 백엔드 `f9a475d` 배포와 readiness `UP`, 이후 Android 검수 및 DB 대조가 있다. 이는 그 시점과 시나리오의 근거다. 12월 1일 추가 조사 당시 스테이징 실행 리비전은 `f9a475d`였고 ACK-46 앱 수정은 로컬 빌드에 들어 있었다. 이후 ACK-46은 `597b10f`로 main에 병합됐다. 해당 리비전이 스테이징에 배포됐는지는 이 분석에서 확인하지 않았다. 현재 운영 가용성, production 배포·트래픽·클라우드 실자원 상태는 이번 분석에서 확인하지 않았다. [ACK-46 환경][e2e46] · [12월 1일 기록][e2edec] · [후속 푸시 조사][pushreport]

## 7. 테스트와 정량적 검증 결과

### 이번 분석에서 실행한 검증

아래 명령의 작업 디렉터리는 독립 복제본 기준이다. 테스트 도구·캐시는 전용 임시 디렉터리에 두고 에뮬레이터·공유 DB·스테이징 및 유료 AI API는 사용하지 않았다. Gradle과 Flutter는 테스트 러너의 로컬 소켓 권한이 필요했다.

| 위치 | 명령 | 결과와 범위 |
| --- | --- | --- |
| `apps/backend` | Java 21 및 격리 `GRADLE_USER_HOME`에서 `./gradlew --offline --no-daemon -Dorg.gradle.vfs.watch=false test --tests 'com.allcheck.ModularityTests' --tests 'com.allcheck.operations.domain.OperationsDomainTest' --tests 'com.allcheck.reception.domain.*' --tests 'com.allcheck.identity.domain.*'` | **231 통과**, 실패·오류·건너뜀 0. JUnit XML 14개에서 집계했다. 모듈 경계·접수/배차/작업/계정의 도메인 규칙에 해당한다. [모듈 테스트][moduleTest] · [업무 도메인 테스트][odtest] |
| `apps/frontend/shared` | 격리 SDK·`PUB_CACHE`에서 `flutter pub get --offline`, `flutter test --no-pub --reporter expanded --concurrency=2` | Flutter 3.50.1/Dart 3.14.0에서 **135 통과**. 위젯·공유 로직과 API 대역을 사용한다. 푸시 열람, 재방문 버전, 사진 업로드 재시도, 채팅 재조회, OCR 후보 적용 등. [공유 위젯 테스트][fltest] · [녹음 큐 테스트][synctest] · [OCR 테스트][ocrtest] |
| `apps/ai` | `uv sync --locked`로 Python 3.13.9 환경 구성 후 공급자 키를 제거하고 `python -m pytest -W error::DeprecationWarning -p no:cacheprovider -rs` | **124 통과**, 건너뜀 0. 최초 실행은 120 통과·4 건너뜀(FFmpeg 도구 없음)이었고, 임시 PATH에 실행 가능한 ffmpeg·ffprobe를 구성한 뒤 다시 실행했다. 공급자와 S3는 테스트 대역이며 WAV 검증 일부는 실제 ffmpeg/ffprobe 프로세스를 사용한다. [AI 파이프라인 테스트][aitest] · [WAV 테스트][sttfftest] |
| 저장소 루트 | `python scripts/validate-api-contracts.py` | **2,163 검사 통과**, 예시 436, 스키마 사례 313, API operation 66. Python 3.9와 도구 `PyYAML 6.0.3`, `openapi-spec-validator 0.7.2`, `jsonschema 4.25.1`. LibreSSL 호환 경고가 있었으나 정적 검사는 종료 코드 0. 수치는 명세와 회귀 데이터의 범위다. [검사 스크립트][contracts] |
| 저장소 루트 | 별도 복사한 잠금 의존성으로 `npm_config_offline=true node scripts/git-conventions.test.cjs` | **63 통과**, 실패 0. 협업 규칙에 해당한다. [Git 규칙 테스트][gittest] |

**미실행.** Spring·PostgreSQL/PostGIS 통합 테스트는 `TEST_DATABASE_URL` 등이 가리키는 별도 테스트 DB가 필요하다. 이 호스트에서 Docker 소켓을 사용할 수 없었고 기존 E2E 세션의 DB나 포트를 재사용하지 않았다. 분석 워커의 DB·HTTP 트랜잭션, 동시 수락 및 SQL 제약, 로그아웃·계정 심사 API, WebSocket과 Flyway 마이그레이션은 이번 실행의 범위 밖이다. 플랫폼 빌드·실기기 검증, Terraform의 배포·모의 provider 테스트, 외부 실연동 재검증도 이번에는 실행하지 않았다. [DB 테스트 연결][testdb] · [백엔드 CI][beci] · [AI 실행 통합 테스트][atest] · [운영 통합 테스트][otest] · [채팅 통합 테스트][chattest]

### 기존 문서의 검수와 증거 범위

| 시점·환경 | 기록된 실행 결과 | 주장에 적용할 범위 |
| --- | --- | --- |
| 11월 29일 로컬 자동 검증 | 공유 Flutter 122개, 임시 PostGIS 백엔드 927개, AI 컨테이너 124개 통과 기록. [기존 집계][e2e29] | 당시 범위의 기록이다. 현재 기준 커밋 전수 테스트 결과는 위 이번 분석 표에 표시한 항목으로 한정한다. |
| 11월 29일 Android 스테이징 | 승인 대기 기사 승인 및 기사 홈 진입, 첫 채팅·답장·읽음, WSS 101. 합성 WAV의 S3 PUT·분석 전 단계·재생을 확인. 당시 SGIS 503과 사진 저장소 503도 재현. [스테이징 표][e2e29] | 두 앱과 백엔드의 부분 실연동이다. 일부 초기 배차 작업은 DB에 모의 제안을 심어 검증했다. |
| 11월 29일 후속 스테이징 | 합성 사진 전후 각 3장으로 보고서 제출, 작업·의뢰 완료, 다음 관리자 화면에서 보고서 확인·비용 수정과 개정 이력, 집계 반영. [보고서 왕복][e2ereport] | 한 Android 에뮬레이터를 역할별로 전환한 시나리오다. 보고서 숫자와 금액은 검수용 데이터다. |
| 11월 30일 ACK-45/46 | SGIS 수정 배포 후 실제 의뢰 등록·후보 검색. ACK-46은 합성 접수와 모의 위치 한 기사로 재배차, Android 푸시 탭, 수락·거절, 재방문 일정 세 상태, 취소와 후속 처리를 확인. `UNREGISTERED` 실패 및 재등록 후 성공도 기록. [ACK-45][e2e45] · [ACK-46][e2e46] | 실제 자동 검색을 거친 왕복 근거다. 실기기 위치, 다수 기사 동시 수락, 상용 푸시 전달률은 추가 검증이 필요하다. |
| 12월 1일 ACK-46 | 종료 상태 기사 알림→로그인→제안, 로그아웃/재로그인 시 토큰 교체, 만료 상세, 합성 WAV의 분석 성공과 개별 알림 탭을 기록. 두 수정 APK의 ADB 인텐트 전달에 이어 관리자 수정 APK에서 실제 FCM 후속 조치 알림을 약 10분 뒤 탭해 최신 취소 상세로 이동한 기록이 있다. [앱 종료·분석 기록][e2edec] · [관리자 실제 FCM 재검증][adminpush] | 프로세스 종료는 강제 중지와 구별한다. ADB 탭 재현과 실제 FCM 수신을 각각 구분한다. |
| 12월 1일 푸시 미수신 추가 조사 | 한 검수 사례에서 후보 없음과, 제안은 생성됐으나 기사 계정에 등록 기기가 없어 발송 작업이 생성되지 않은 경우를 구분했다. 후자는 제안 3건, 기기 등록과 `PUSH_OFFER` 0건을 조회했다. [추가 조사][pushreport] | 특정 조사 구간과 계정의 근거다. 해당 사례의 FCM 우선순위·TTL은 발송 단계에 도달하지 않았으며 모든 미수신의 원인은 미확인이다. |
| 12월 1일 관리자 통계 | 서울 날짜 기준 최근 30일의 합성·검수 데이터에서 전체 7, 진행 1, 완료 1, 취소 5, 총 작업비 1,200원이 DB 조회와 일치한 기록. [통계 검수][e2estats] | 특정 검수 데이터의 집계 정합성이다. 운영 규모와 매출 수치는 미확인이다. |

자동 테스트에서는 승인되지 않은 기사, 만료, 잘못된 체크섬, 공급자 타임아웃, 버전·중복과 경합, 권한 차단 등의 오류를 다룬다. 여러 앱을 한 번에 실행해 서비스 전체를 검증하는 자동 E2E 결과는 찾지 못했다. 위 수치는 테스트 수, 검수 데이터 또는 설정값이다. 처리율·p95/p99·정확도·실사용자·개선율은 **미측정**이며 비기능 요구사항도 성능 목표 수치를 추후 결정으로 둔다. [운영 통합 테스트][otest] · [AI 실행 테스트][atest] · [비기능 요구사항][nfr]

## 8. 기술적 문제 해결 사례

| 문제와 발생 조건 | 원인 또는 제약 | 검토한 대안 | 선택 및 구현 | 검증 근거 | 남은 한계 |
| --- | --- | --- | --- | --- | --- |
| 의뢰 등록이 SGIS 조회에서 503으로 실패 | 기존 인증 호스트가 새 호스트로 302를 반환했고, 주소 후보가 모호하면 잘못된 배차 위치가 될 수 있다. | **기록**에 이전·새 호스트 응답 비교가 있다. 리다이렉트 허용이나 불완전 일치 허용은 비교 가능한 대안이며 당시 검토 여부는 미확인이다. | 새 공식 HTTPS 호스트 직접 호출 및 단일 완전 일치 건물만 사용. 외부 조회 실패에서 확정 접수와 의뢰 등록의 경계 유지. [SGIS 클라이언트][sgis] · [등록 서비스][oservice] | **기존 기록**에 인증과 샘플 주소 3건 응답, 사전 실패 시 의뢰 미생성, 패치 후 스테이징 자동 검색 결과가 있다. [장애 및 수정 기록][sgisfix] · [수정 후 E2E][e2e45] | 실제 주소 분포에서 지오코딩 성공률 미측정. 애매한 주소는 확인·수정이 필요하다. |
| 여러 기사의 동시 수락 또는 같은 기사의 여러 의뢰 수락 | 제안 발급 이후 위치·점유·회차·기한이 바뀌며 이전 화면과 DB 상태가 어긋날 수 있다. | **설계 의도에 대한 추론**. 앱 응답 순서나 인스턴스 메모리 잠금, 영속 계층의 잠금·제약을 비교할 수 있다. 당시 대안 검토 이력은 미확인이다. | 의뢰·기사 잠금, 수락 직전 자격 검사, 영수증, 부분 유니크 제약을 조합한다. 첫 수락·작업 생성·의뢰 변경을 한 트랜잭션에 넣는다. [수락][otx] · [명령 제어][commands] · [DB 제약][opdb] · [작업 점유 제약][workdb] | **로컬 실행** 도메인 테스트. **코드** PostgreSQL 동시 수락·중복 점유 통합 시나리오. **기존 기록** 한 기사 앱 수락과 작업 상세 확인. [통합 테스트][otest] · [스테이징][e2e46] | 여러 기사·다중 인스턴스의 실제 경합과 처리량은 미측정. |
| 분석 오류 또는 불명확한 상담에서 원문과 검토 작업을 보존해야 함 | 공급자 및 단계마다 실패 조건이 다르고 LLM은 문맥을 추정할 수 있다. | **설계 의도에 대한 추론**. 전사·추출을 묶어 한 번에 적용하는 방식과 단계별 체크포인트 및 사람 검토를 비교할 수 있다. 자체 모델·프롬프트 전략의 정량 비교 자료는 미확인이다. | 원문 DB 저장 이후 엄격한 추출을 호출하고 최신 분석·버전·시간을 확인한다. 실패나 누락 시 사람이 원문을 기반으로 확정한다. [분석 트랜잭션][atx] · [프롬프트][consult] · [접수 규칙][reception] | **로컬 실행** AI 오류·스키마·전사 연결 테스트. **코드** 원문 저장 실패와 구조화 실패를 분리한 DB 테스트. **기존 기록** 합성 WAV 분석 성공. [AI 파이프라인][aitest] · [DB 실패 테스트][atest] · [합성 샘플][e2eai] | 실통화 정확도와 보정 비용, 공급자 장시간 장애에서 수동 업무량은 미측정. |
| 앱이 백그라운드에 있거나 현재 화면에서 다시 활성화될 때 배차 수신·탭 추적 | FCM 접수, OS 표시, 인증된 서버 수신/열람의 시점이 다르다. Android `onNewIntent`가 저장만 하면 생명주기 전환 없이 Flutter가 인텐트를 읽지 못했다. | **기록**에 생명주기 시점 읽기와 즉시 콜백 전달의 수정 전후가 있다. 프로세스가 없을 때 OS 수신만으로 기록할지는 팀 결정이 남았다. | `60c0e08`은 백그라운드 메시지를 앱의 수신 기록에 연결했다. `292fac3`는 두 Android 앱이 즉시 Flutter에 탭 이벤트를 전하고 기존 일회 소비·인증을 거치게 했다. [Flutter 알림][push] · [관리자 네이티브][adminnative] · [기사 네이티브][drivernative] | **로컬 실행** 공유 위젯 135개. **기존 기록** 탭 전 수신·탭 후 열람, 종료·재로그인·만료 검수 및 ADB 전후 비교. [ACK-46][e2e46] · [Android 보완 검수][e2edec] | 후속 검수에서 수정 관리자 APK의 로그인 후 실제 FCM 지연 탭을 확인했다. OS 묶음, 토큰 자동 복구, iOS 및 실제 단말 검수는 남아 있다. [관리자 실제 FCM 재검증][adminpush] |

## 9. 발표에서 강조할 핵심 기여

| 기여 | 업무 문제, 기술 접근과 설명 가치 | 근거·평가 항목 | 주장할 수 있는 범위와 한계 |
| --- | --- | --- | --- |
| **상담 원문을 보존하는 검토형 AI 접수** | 전화로 전달된 비정형 상담에서 의뢰에 필요한 작업 유형·주소·시간 등을 옮기는 문제에 대응한다. STT 원문, 엄격한 구조화 초안, 사람 확정을 연결하고 단계 실패 후에도 확인·정정할 수 있도록 한다. | AI 호출과 버전·실행 기한 검증, 자동 테스트와 합성 WAV 스테이징. **기술성**, 현장 검토를 포함한 결합 관점의 **독창성**, 전사·입력·재확인 시간을 줄일 수 있다는 **기대효과 가설**. [STT][stt] · [구조화][consult] · [분석 상태][atx] · [기존 분석][e2eai] | 검토용 초안 생성과 실패 보존을 주장할 수 있다. 자체 모델 개발·시장 최초·정확도·절감률은 근거가 없다. |
| **실시간 자격 재확인과 원자적 작업 배정** | 기사 위치와 대기가 바뀌어도 현재 자격을 다시 확인하고 제안·회차·작업의 정합성을 유지한다. 위치 검색뿐 아니라 응답 기한, 다중 시도, 한 기사 점유 및 후속 처리까지 모델링했다. | PostGIS, DB 큐와 실행 토큰, 잠금·유니크 제약, 경합 테스트 코드, 한 기사 스테이징 왕복. **기술성**, 가용성·공간·작업 상태를 결합한 **독창성**, 유효 후보 확인과 중복 처리 부담 감소라는 **기대효과 가설**. [후보 검색][search] · [수락·취소][otx] · [통합 검증][otest] · [스테이징 왕복][e2e46] | 배차 정책 및 정합성 설계와 확인된 왕복을 주장할 수 있다. 실제 배차 시간 절감·전달률·대규모 경합 결과는 미측정이다. |
| **사진부터 보고서 변경 이력까지 이어지는 마감** | 현장 증빙과 완료 상태, 관리자의 사후 수정이 서로 어긋날 수 있다. 사진을 검증한 뒤 보고서와 완료 상태를 원자적으로 저장하고 원본·변경 사유·수정자를 남긴다. | 보고서 트랜잭션, 사진 재시도 위젯 테스트, 관리자·기사와 DB의 합성 사진 왕복. **기술성**과 추적 가능성의 **기대효과**에 연결된다. [보고서 트랜잭션][reporttx] · [저장 모델][report] · [위젯 검증][fltest] · [보고서 왕복][e2ereport] | 특정 조건에서의 작업 마감·수정 추적을 주장할 수 있다. 실제 보고 누락 감소와 감사 소요 시간은 미측정이다. |

외부 비교 근거를 확보하기 전 독창성은 전화 상담부터 검토·배차·마감까지 결합한 업무 흐름과 설계 판단의 설명으로 한정한다.

## 10. 한계와 사용자 확인 필요 사항

- **현장 근거.** 대상 업체 규모와 역할 분담, 기존 도구나 수작업 순서, 대표 누락·오배차 사례, 건당 기존 소요 시간과 표본 확보 가능 여부를 확인해야 한다.
- **실데이터 활용 조건.** 동의와 비식별화, 녹음·전사·위치·작업 사진의 보관/삭제, 외부 공급자 전송 범위, 제공 가능한 라벨 데이터와 실제 검수용 사업자·기사 계정을 확인해야 한다. 문서·시연에는 합성 데이터 또는 공개 승인을 받은 자료가 적합하다.
- **검수 기준.** 최신 배포 SHA·AI 이미지 digest·앱 빌드와 Android 기기 유형, 현재 E2E 세션의 완료 증거, Softphone/물리 GPS/OCR, iOS 대상 여부를 확인해야 한다. Android FCM 묶음과 전경 탭 정책, OS 수신의 감사 범위는 팀 결정 항목이다. 팀원 제보는 동일 계정·알림 종류, 앱 권한/기기 등록과 사용 빌드를 확인해야 해석할 수 있다. [남은 검수][e2eremaining] · [12월 1일 후속 결정][e2efollow] · [기사 푸시 추가 조사][pushreport]
- **정량 근거.** 상담·OCR 정확도, 처리시간 분포, 지오코딩 성공률, 후보 검색·수락 시간, 푸시 도달률, 다중 인스턴스 부하, 필드 편집률, 실운영 사용량과 개선율은 미측정이다. 운영 백업·복구, 모니터링과 가용성 상태는 읽기 권한과 기록을 확보해야 확인할 수 있다. [비기능 요구사항][nfr] · [관측 관련 검수][e2e29]

## 11. 후속 작업 우선순위

1. **기존 E2E 검수 종료 후 발표용 기준 실행을 고정한다.** 팀과 앱 빌드·Backend SHA/AI digest 및 합성 데이터 세트를 기록하고, 두 앱에서 수동 WAV → 사람 검토 → 실제 의뢰 등록·후보·수락 → 사진 보고·관리자 확인의 연결을 동일 사례로 검증한다. 최신 세션 로그에 이미 같은 시나리오가 있으면 해당 기록을 확보한다. 푸시 분기 중에서는 팀원 기사 앱의 기기 등록을 확인하고 신규 제안 수신을 재검증한다.
2. **정합성과 실패 근거를 보강한다.** 전용 PostGIS에서 백엔드 통합 테스트를 돌려 수락 경합·만료·파일 실패·권한 차단 결과를 보존한다. Android에서 Softphone 연속 자동 흐름과 복구 시나리오, 물리 GPS·카메라·OCR을 검수한다. iOS가 발표 범위라면 별도 기기·빌드 결과를 확보한다.
3. **효과 측정의 기준을 만든다.** 현장 업무 인터뷰와 수동 기준선을 확보하고, 4절의 라벨 평가와 시간·편집률·오류 측정을 수행한다. 규모별 부하 측정과 비용·보관 정책의 근거는 결과가 있는 범위에서 Appendix에 사용할 수 있다.

<!-- 저장소 근거 링크 -->
[admin]: ../../apps/frontend/shared/lib/src/admin.dart#L7
[adminaccount]: ../../apps/backend/src/main/kotlin/com/allcheck/identity/application/account/AdminAccountTransactions.kt#L125
[adminlogin]: ../../apps/backend/src/main/kotlin/com/allcheck/identity/application/login/AdminLoginService.kt#L17
[adminnative]: ../../apps/frontend/admin/android/app/src/main/kotlin/kr/allcheck/flutter/admin/MainActivity.kt#L27
[adminpolicy]: ../../apps/backend/docs/administrator-accounts.md?plain=1#L3
[adminpush]: ../../fix-document.md?plain=1#L321
[aiapi]: ../../apps/ai/app/main.py#L29
[aici]: ../../.github/workflows/ai-ci.yml#L23
[aiclient]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/infrastructure/ai/AiClient.kt#L21
[aidoc]: ../../apps/ai/README.md?plain=1#L124
[aidocker]: ../../apps/ai/Dockerfile#L7
[aischema]: ../../apps/ai/app/analysis_schemas.py#L51
[aitest]: ../../apps/ai/tests/test_ai_pipeline.py#L40
[arch]: ../../apps/backend/docs/architecture.md?plain=1#L33
[aservice]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/application/analysis/ReceptionAnalysisService.kt#L33
[asstatus]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/domain/vo/analysis/ReceptionAnalysisStatus.kt#L4
[atest]: ../../apps/backend/src/test/kotlin/com/allcheck/reception/application/analysis/ReceptionAnalysisExecutionTest.kt#L109
[atx]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/application/analysis/ReceptionAnalysisTransactions.kt#L52
[autofill]: ../../apps/frontend/shared/test/reception_autofill_test.dart#L119
[aworker]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/application/analysis/ReceptionAnalysisWorker.kt#L56
[basecfg]: ../../apps/backend/src/main/resources/application.yml#L59
[beagents]: ../../apps/backend/AGENTS.md?plain=1#L42
[beci]: ../../.github/workflows/backend-ci.yml#L10
[br]: ../../apps/backend/docs/business-specification.md?plain=1#L550
[build]: ../../apps/backend/build.gradle.kts#L3
[cd]: ../../.github/workflows/deploy.yml#L3
[cdreadiness]: ../../.github/workflows/deploy.yml#L248
[chat]: ../../apps/backend/src/main/kotlin/com/allcheck/chat/application/ChatService.kt#L64
[chatdelivery]: ../../apps/backend/src/main/kotlin/com/allcheck/chat/application/ChatEventDelivery.kt#L64
[chattest]: ../../apps/backend/src/test/kotlin/com/allcheck/chat/ChatIntegrationTest.kt#L130
[ci]: ../../.github/workflows/application-ci.yml#L9
[clova]: ../../apps/ai/app/transcribe.py#L320
[collector]: ../../apps/frontend/admin/android/app/src/main/kotlin/kr/allcheck/flutter/admin/RecordingCollector.kt#L25
[commands]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsCommands.kt#L30
[compose]: ../../infra/compose/app-data.docker-compose.yml#L2
[consult]: ../../apps/ai/app/consultation.py#L22
[contracts]: ../../scripts/validate-api-contracts.py#L1
[dashboard]: ../../apps/backend/src/main/kotlin/com/allcheck/dashboard/presentation/api/DashboardApi.kt#L38
[dashquery]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/infrastructure/query/OperationsDashboardQueries.kt#L23
[dashservice]: ../../apps/backend/src/main/kotlin/com/allcheck/dashboard/application/DashboardService.kt#L27
[deploy]: ../../infra/scripts/deploy.sh#L41
[dispatch]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/dispatch/application/DispatchService.kt#L50
[dococr]: ../../apps/frontend/shared/lib/src/business_document.dart#L6
[download]: ../../apps/ai/app/transcribe.py#L187
[driver]: ../../apps/frontend/shared/lib/src/driver.dart#L1
[driveradapter]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/infrastructure/dispatch/DriverDispatchAdapter.kt#L15
[drivernative]: ../../apps/frontend/driver/android/app/src/main/kotlin/kr/allcheck/flutter/driver/MainActivity.kt#L40
[driverstate]: ../../apps/backend/src/main/kotlin/com/allcheck/driver/application/dispatch/DriverDispatchStateService.kt#L29
[e2e29]: ../../fix-document.md?plain=1#L158
[e2e45]: ../../fix-document.md?plain=1#L261
[e2e46]: ../../fix-document.md?plain=1#L277
[e2eai]: ../../fix-document.md?plain=1#L299
[e2edec]: ../../fix-document.md?plain=1#L290
[e2efollow]: ../../fix-document.md?plain=1#L307
[e2eremaining]: ../../fix-document.md?plain=1#L64
[e2ereport]: ../../fix-document.md?plain=1#L250
[e2escope]: ../../fix-document.md?plain=1#L95
[e2estats]: ../../fix-document.md?plain=1#L298
[edge]: ../../infra/compose/edge.docker-compose.yml#L1
[fcm]: ../../apps/backend/src/main/kotlin/com/allcheck/global/notification/FcmClient.kt#L30
[fltest]: ../../apps/frontend/shared/test/dispatch_chat_flow_test.dart#L199
[flutter]: ../../apps/frontend/shared/lib/allcheck_ui.dart#L48
[fr02]: ../../docs/requirements/functional-requirements/fr-02-call-recording-collection-and-stt-transcription.md?plain=1#L7
[fr03]: ../../docs/requirements/functional-requirements/fr-03-ai-consultation-analysis-and-structuring.md?plain=1#L7
[fr05]: ../../docs/requirements/functional-requirements/fr-05-request-registration-and-dispatch-candidate-selection.md?plain=1#L11
[fr16]: ../../docs/requirements/functional-requirements/fr-16-work-history-and-statistics-management.md?plain=1#L9
[frontdoc]: ../../apps/frontend/README.md?plain=1#L5
[gittest]: ../../scripts/git-conventions.test.cjs#L1
[jwt]: ../../apps/backend/src/main/kotlin/com/allcheck/global/security/jwt/JwtAuthenticationFilter.kt#L20
[kakao]: ../../apps/backend/src/main/kotlin/com/allcheck/identity/application/login/KakaoLoginService.kt#L15
[limits]: ../../apps/backend/src/main/kotlin/com/allcheck/global/ratelimit/RequestLimitService.kt#L9
[localcfg]: ../../apps/backend/src/main/resources/application-local.yml#L1
[localcompose]: ../../infra/compose/compose.local.yml#L1
[moduleTest]: ../../apps/backend/src/test/kotlin/com/allcheck/ModularityTests.kt#L27
[nfr]: ../../docs/requirements/non-functional-requirements/non-functional-requirements.md?plain=1#L7
[nts]: ../../apps/backend/src/main/kotlin/com/allcheck/driver/infrastructure/registration/NtsBusinessClient.kt#L16
[ntsrecord]: ../../fix-document.md?plain=1#L143
[ocrlimit]: ../../apps/frontend/BACKEND-INTEGRATION.md?plain=1#L203
[ocrscreen]: ../../apps/frontend/shared/lib/src/business_ocr.dart#L22
[ocrtest]: ../../apps/frontend/shared/test/registration_ocr_test.dart#L74
[odtest]: ../../apps/backend/src/test/kotlin/com/allcheck/operations/domain/OperationsDomainTest.kt#L17
[oldfront]: ../../apps/frontend/BACKEND-INTEGRATION.md?plain=1#L211
[opapi]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/presentation/api/OperationsApi.kt#L63
[opdb]: ../../apps/backend/src/main/resources/db/migration/V18__create_operations_aggregates.sql#L4
[optypes]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/OperationsTypes.kt#L8
[oqueries]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsQueries.kt#L53
[oservice]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsService.kt#L21
[otasks]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsTaskTransactions.kt#L49
[otest]: ../../apps/backend/src/test/kotlin/com/allcheck/operations/OperationsIntegrationTest.kt#L173
[otx]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsTransactions.kt#L45
[oworker]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsWorker.kt#L80
[photos]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/work/infrastructure/storage/WorkPhotoStorage.kt#L17
[prodcfg]: ../../apps/backend/src/main/resources/application-prod.yml#L1
[push]: ../../apps/frontend/shared/lib/src/push.dart#L58
[pushreport]: ../../fix-document.md?plain=1#L313
[reception]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/domain/entity/Reception.kt#L206
[receptionui]: ../../apps/frontend/shared/lib/src/receptions.dart#L193
[recording]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/application/recording/ReceptionRecordingService.kt#L28
[rectx]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/application/recording/ReceptionRecordingTransactions.kt#L74
[registerdriver]: ../../apps/backend/src/main/kotlin/com/allcheck/driver/application/registration/DriverRegistrationService.kt#L21
[report]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/work/application/ReportService.kt#L33
[reportentity]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/work/domain/entity/WorkReport.kt#L20
[reporttx]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsReportTransactions.kt#L22
[rootdoc]: ../../README.md?plain=1#L17
[rops]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/ReceptionOperations.kt#L7
[round]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/dispatch/domain/entity/DispatchRound.kt#L47
[rpush]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/application/notification/ReceptionPushTransactions.kt#L48
[rquery]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/application/review/ReceptionQueryService.kt#L43
[s3]: ../../infra/terraform/s3/main.tf#L1
[s3iam]: ../../infra/terraform/s3/iam.tf#L1
[search]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/coordination/application/OperationsTaskTransactions.kt#L68
[security]: ../../apps/backend/src/main/kotlin/com/allcheck/global/security/SecurityConfig.kt#L35
[session]: ../../apps/backend/src/main/kotlin/com/allcheck/identity/application/session/SessionLifecycleService.kt#L36
[sgis]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/infrastructure/geo/SgisGeocoder.kt#L52
[sgisfix]: ../../fix-document.md?plain=1#L232
[socket]: ../../apps/backend/src/main/kotlin/com/allcheck/chat/presentation/socket/ChatSocketHandler.kt#L28
[spatial]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/infrastructure/geo/OperationsSpatial.kt#L13
[ssm]: ../../.github/scripts/send-application-deployment.sh#L1
[stt]: ../../apps/ai/app/transcribe.py#L401
[sttfftest]: ../../apps/ai/tests/test_transcribe.py#L429
[stttest]: ../../apps/ai/tests/test_transcribe.py#L184
[sync]: ../../apps/frontend/shared/lib/src/recording_collection.dart#L74
[synctest]: ../../apps/frontend/shared/test/recording_collection_test.dart#L132
[taskdb]: ../../apps/backend/src/main/resources/db/migration/V19__persist_operations_commands_and_tasks.sql#L1
[taskrepo]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/infrastructure/repository/OperationsRepositories.kt#L19
[testdb]: ../../apps/backend/src/test/kotlin/com/allcheck/support/PostgresTestSchema.kt#L22
[tfapp]: ../../infra/terraform/application/main.tf#L10
[tfi]: ../../infra/terraform/application/iam.tf#L7
[transcriptdb]: ../../apps/backend/src/main/resources/db/migration/V4__store_transcript_originals_in_database.sql#L1
[wav]: ../../apps/backend/src/main/kotlin/com/allcheck/reception/domain/vo/recording/WavRecording.kt#L19
[wif]: ../../infra/terraform/fcm/wif.tf#L26
[work]: ../../apps/backend/src/main/kotlin/com/allcheck/operations/work/domain/entity/WorkOrder.kt#L71
[workdb]: ../../apps/backend/src/main/resources/db/migration/V14__create_work_orders.sql#L10
[workui]: ../../apps/frontend/shared/lib/src/work_actions.dart#L142
