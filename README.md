# Delivery Monitor



## 클라우드 기반 해외 배송 이상 탐지 및 모니터링 시스템



### 1. 프로젝트 정보



| 항목 | 내용 |

|---|---|

| 과목 | 인프라구축 및 설계 |

| 소속 | 단국대학교 컴퓨터공학과 |

| 학번 | 32224912 |

| 이름 | 한지수 |

| 프로젝트명 | Delivery Monitor |

| 구축 환경 | Solid Cloud |

| 인프라 관리 | Terraform |

| 핵심 설계 우선순위 | 성능 및 확장성, 가용성 |



### 2. 프로젝트 소개



Delivery Monitor는 해외 배송 정보와 배송 이력을 기반으로 배송 지연, 통관 보류, 배송 실패 등의 이상 상태를 자동으로 탐지하고, 위험 등급 및 권장 대응 방법을 제공하는 웹 서비스이다.



본 프로젝트에서는 애플리케이션 구현뿐만 아니라 부하 분산, 서버 이중화, 데이터 캐싱, 실시간 모니터링, 백업 및 복구, Terraform 기반 인프라 자동화를 적용하여 클라우드 서비스 운영 환경을 구축하였다.



### 3. 주요 기능



- 해외 배송 정보 등록 및 조회

- 배송 상태 및 배송 이력 관리

- 배송 이상 상태 자동 탐지

- NORMAL, WARNING, CRITICAL 위험 등급 분류

- 이상 상태별 권장 대응 방법 제공

- Redis 기반 조회 결과 캐싱

- Nginx 기반 부하 분산 및 장애 대응

- Prometheus 기반 서비스 및 인프라 모니터링

- PostgreSQL 데이터베이스 백업 및 복구

- Terraform 기반 인프라 구축 및 재현성 검증

- TFLint 및 OPA 기반 인프라 코드 검증



### 4. 시스템 아키텍처



총 6대의 가상 머신으로 인프라를 구성하였다.



| 서버 | 수량 | vCPU | RAM | 역할 |

|---|---:|---:|---:|---|

| Load Balancer | 1 | 1 | 2 GiB | 요청 분산 및 장애 대응 |

| Application Server | 2 | 2 | 4 GiB | 웹 서비스 및 이상 탐지 |

| Database Server | 1 | 2 | 4 GiB | 배송 정보 및 이력 저장 |

| Cache Server | 1 | 1 | 2 GiB | Redis 캐싱 |

| Monitoring Server | 1 | 1 | 2 GiB | 서비스 및 자원 모니터링 |

| 합계 | 6 | 7 | 14 GiB | |



사용자의 요청은 Nginx Load Balancer를 통해 두 애플리케이션 서버로 분산된다. 애플리케이션 서버는 PostgreSQL과 Redis를 이용하여 배송 정보를 처리하며, Prometheus는 각 서버의 상태와 서비스 성능 지표를 수집한다.



### 5. 사용 기술



| 구분 | 기술 |

|---|---|

| Cloud Infrastructure | Solid Cloud, Apache CloudStack |

| Infrastructure as Code | Terraform |

| Operating System | Ubuntu Linux |

| Backend | Python, Flask |

| WSGI Server | Gunicorn |

| Frontend | HTML, CSS, JavaScript |

| Load Balancer | Nginx |

| Database | PostgreSQL |

| Cache | Redis |

| Monitoring | Prometheus, Node Exporter |

| Load Testing | k6 |

| Static Analysis | TFLint |

| Policy as Code | OPA, Rego |

| Deployment Automation | PowerShell, Bash |



### 6. 프로젝트 디렉터리 구성



| 경로 | 설명 |

|---|---|

| `README.md` | 프로젝트 소개 및 실행 안내 |

| `ai-log.md` | AI 활용 기록 및 검증 내용 |

| `THIRD_PARTY.md` | 외부 기술 및 오픈소스 라이선스 |

| `docs/` | 최종 보고서 PDF, Markdown 및 이미지 |

| `terraform/` | Terraform 인프라 정의 코드 |

| `app/` | 웹 서비스 및 이상 탐지 소스코드 |

| `config/` | 서버별 서비스 설정 파일 |

| `scripts/` | 자동 배포 및 통합 검증 스크립트 |

| `tests/` | 부하 테스트 코드 |

| `policies/` | OPA 정책 및 테스트 코드 |

| `scenarios/` | 장애 대응 및 사용자 증가 시나리오 |

| `evidence/` | 실험 및 검증 증빙자료 |

| `.gitignore` | 민감정보 및 불필요한 파일 제외 설정 |



### 7. 인프라 구축 및 실행 방법



#### 7.1 사전 준비



- Solid Cloud 계정 및 API 접근 권한

- 학교 클라우드 접속을 위한 VPN 연결

- Terraform 설치

- SSH 공개키 및 개인키 준비

- Windows PowerShell 및 OpenSSH

- TFLint 및 OPA 설치



실제 API 인증정보와 SSH 개인키, 데이터베이스 비밀번호는 보안상의 이유로 제출 파일에 포함하지 않는다.



#### 7.2 Terraform 인프라 구축



프로젝트 루트 디렉터리에서 다음 명령어를 실행한다.



```powershell

cd terraform

Copy-Item terraform.tfvars.example terraform.tfvars

notepad terraform.tfvars

```



사용 환경에 맞는 CloudStack API 정보와 SSH 공개키 경로 등을 입력한다.



```powershell

terraform init

terraform fmt -check -recursive

terraform validate

terraform plan -out=deploy.tfplan

terraform apply deploy.tfplan

terraform output

```



Terraform을 통해 Load Balancer, Application Server 2대, Database Server, Cache Server, Monitoring Server를 생성한다.



#### 7.3 애플리케이션 및 서비스 자동 배포



Terraform으로 생성된 서버의 IP 주소는 Terraform Output을 통해 확인한다.



자동 배포 스크립트는 해당 IP 주소를 기반으로 서버별 설정을 생성하고 필요한 패키지 및 서비스를 설치한다.



Terraform 디렉터리에서 다음 명령어를 실행하여 사전 점검을 수행한다.



```powershell

powershell -ExecutionPolicy Bypass -File ..\\scripts\\deploy.ps1

```



신규 인프라에 실제 배포를 수행한다.



```powershell

powershell -ExecutionPolicy Bypass -File ..\\scripts\\deploy.ps1 -Apply

```



기존 데이터베이스 백업 파일이 있는 경우 다음과 같이 복구를 포함하여 배포할 수 있다.



```powershell

powershell -ExecutionPolicy Bypass -File ..\\scripts\\deploy.ps1 -Apply -BackupFile "<BACKUP_FILE_PATH>"

```



백업 파일은 별도로 안전하게 보관하며 제출 파일에는 포함하지 않는다.



#### 7.4 통합 검증



```powershell

powershell -ExecutionPolicy Bypass -File ..\\scripts\\verify.ps1

```



SSH 접속, 서비스 실행 상태, 데이터베이스, Redis, 애플리케이션, Load Balancer 및 Prometheus 상태를 검증한다.



#### 7.5 서비스 접속



학교 클라우드 VPN에 연결한 후 Terraform Output에서 확인한 서버 IP 주소를 이용하여 접속한다.



| 서비스 | 접속 주소 |

|---|---|

| Delivery Monitor | `http://<LB_IP>` |

| Application Server 1 | `http://<APP1_IP>:8000` |

| Application Server 2 | `http://<APP2_IP>:8000` |

| Prometheus | `http://<MONITOR_IP>:9090` |



실제 서버 IP 주소는 인프라 재구축 시 변경될 수 있다.



### 8. 주요 검증 결과



#### 8.1 성능 검증



k6를 이용하여 단계별 부하 테스트를 수행하였으며, Prometheus를 통해 서버별 CPU, 메모리, 네트워크 및 디스크 사용량을 분석하였다.



Nginx 연결 제한 조정, Gunicorn 실행 구조 개선, Keep-Alive 적용, 요약 응답 캐싱 및 로그 처리 개선을 수행하였다.



| 검증 항목 | 결과 |

|---|---|

| 초기 목표 부하 | 50 RPS |

| 10배 증가 시나리오 | 500 RPS |

| 추가 고부하 실험 | 2,000 RPS 목표 |

| 내부 고부하 실험 최종 평균 응답시간 | 32.04 ms |

| 내부 고부하 실험 최종 p95 | 168.03 ms |

| 내부 고부하 실험 실제 처리율 | 약 1,987.17 RPS |

| 내부 고부하 실험 HTTP 요청 실패율 | 0.00% |

| 내부 고부하 실험 캐시 적중률 | 99.98% |

| 내부 고부하 실험 미실행 반복 횟수 | 761 |



2,000 RPS 고부하 실험에서는 성능 개선 효과를 확인하였으나, 일부 반복 요청이 실행되지 않아 모든 성능 기준을 충족하지는 못하였다.



#### 8.2 가용성 검증



Application Server 1을 중단한 상태에서 Application Server 2가 요청을 처리하는지 검증하였다.



| 검증 항목 | 결과 |

|---|---|

| 전체 검증 요청 | 829건 |

| 성공 요청 | 829건 |

| 실패 요청 | 0건 |

| 장애 검증 구간 요청 성공률 | 100% |

| App1 중단 상태에서 성공한 요청 | 370건 |

| App1 복구 후 서비스 재참여 | 확인 |



해당 결과는 제한된 장애 실험 구간의 측정 결과이며, 장기간 운영 가용성을 보장하는 수치는 아니다.



#### 8.3 백업 및 복구 검증



PostgreSQL의 pg_dump 및 pg_restore를 이용하여 데이터베이스 백업과 복구를 수행하였다.



| 검증 항목 | 결과 |

|---|---|

| 배송 정보 | 15건 |

| 배송 이벤트 | 32건 |

| 전체 복구 데이터 | 47건 |

| 데이터 복구 일치율 | 100% |

| 원본 및 복구 데이터 체크섬 | 일치 |

| 백업 실행시간 | 약 0.13초 |

| 복구 실행시간 | 약 0.10초 |



백업 및 복구 실행시간은 데이터베이스 명령어 수행시간이며, 전체 서비스 복구시간과는 구분한다.



#### 8.4 Terraform 및 정책 검증



| 검증 항목 | 결과 |

|---|---|

| Terraform Format | PASS |

| Terraform Validate | PASS |

| TFLint | PASS |

| Terraform Destroy 및 Apply | 완료 |

| 신규 가상 머신 재구축 | 6대 |

| 재구축 후 통합 검증 | 31/31 PASS |

| OPA 정책 단위 테스트 | 8/8 PASS |

| 실제 인프라 정책 위반 | 0건 |

| 재구축 후 데이터 무결성 | 확인 |



### 9. 시나리오 검증



| 시나리오 | 주요 내용 |

|---|---|

| S1 | 애플리케이션 서버 일부 장애 발생 및 서비스 연속성 검증 |

| S2 | 사용자 및 요청량 10배 증가에 따른 성능과 확장성 검증 |



각 시나리오의 상황, 목표, 대응 과정, 검증 결과 및 개선 방향은 `scenarios/`와 최종 보고서에 정리하였다.



### 10. 보고서 및 증빙자료



#### 10.1 최종 보고서



- `docs/32224912_한지수_인프라_기말과제.pdf`

- `docs/REPORT.md`

- `docs/images/`



#### 10.2 실험 및 검증 자료



| 경로 | 내용 |

|---|---|

| `evidence/performance/` | 부하 테스트 및 성능 측정 결과 |

| `evidence/availability/` | 서버 장애 및 가용성 검증 결과 |

| `evidence/backup/` | 데이터베이스 백업 및 복구 검증 결과 |

| `evidence/terraform/` | Terraform 구축 및 재현성 검증 결과 |

| `evidence/security/` | 정적 분석 및 정책 검증 결과 |

| `evidence/supplementary_evidence/` | 추가 실행 화면 및 증빙 보고서 |



#### 10.3 추가 증빙 보고서



`evidence/supplementary_evidence/` 폴더에 다음 자료를 포함하였다.



| 자료 | 주요 내용 |

|---|---|

| 웹 구현 실제 실행화면 스크린샷 및 추가 스크린샷 | 웹 서비스 구현 및 실제 실행 화면 |

| 증거화면캡처 및 백업 보고서_2.pdf | 단계별 부하 실험 및 Prometheus 모니터링 |

| 증거화면캡처 및 백업 보고서_3.pdf | 고부하 실험, 병목 분석 및 성능 개선 |

| 증거화면캡처 및 백업 보고서_4.pdf | Terraform 구축, 자동 배포 및 재현성 검증 |



### 11. 보안 및 민감정보 관리



실제 API Key, Secret Key, SSH 개인키, 서비스 비밀번호 및 Terraform State 파일은 제출 대상에서 제외한다.



환경 설정에 필요한 정보는 예시 설정 파일을 참고하여 실행 환경에 맞게 별도로 입력한다.



본 프로젝트의 부하 및 장애 테스트는 과제 수행을 위해 구축한 클라우드 환경을 대상으로 수행하였다.



### 12. 프로젝트 한계 및 향후 개선 방향



- 실제 해외 배송업체 API 연동

- 배송 이상 상태 실시간 알림 기능

- 자동 확장 기능 도입

- 데이터베이스 및 Load Balancer 이중화

- HTTPS 및 사용자 인증 적용

- 정기 백업 및 장애 알림 자동화

- CI/CD 기반 배포 자동화 고도화

- 장기간 서비스 운영 및 가용성 측정



### 13. AI 활용 및 외부 기술



AI 활용 내역과 검증 과정은 `ai-log.md`에 정리하며, 사용한 외부 기술 및 오픈소스 라이선스 정보는 `THIRD_PARTY.md`에 정리한다.

---

### 14. 주요 제출 자료 및 평가 항목별 바로가기

프로젝트의 주요 구현 코드, 실험 결과 및 검증 자료를
평가 항목별로 확인할 수 있도록 아래와 같이 정리하였다.

#### 14.1 최종 프로젝트 보고서

- [최종 프로젝트 보고서 PDF](docs/32224912_한지수_인프라_기말과제.pdf)
- [최종 프로젝트 보고서 Markdown](docs/REPORT.md)

#### 14.2 애플리케이션 구현 코드

- [Flask 애플리케이션](app/app.py)
- [배송 이상 상태 탐지 알고리즘](app/detector.py)
- [데이터베이스 연동 코드](app/database.py)
- [데이터베이스 초기화 SQL](app/init.sql)
- [샘플 데이터 생성 코드](app/seed.py)
- [Python 라이브러리 목록](app/requirements.txt)
- [환경변수 설정 예시](app/.env.example)
- [웹 페이지 HTML](app/templates/index.html)
- [웹 페이지 CSS](app/static/style.css)
- [웹 페이지 JavaScript](app/static/dashboard.js)

#### 14.3 Terraform 인프라 구축 코드

- [Terraform 인프라 구성](terraform/main.tf)
- [Terraform 변수 정의](terraform/variables.tf)
- [Terraform 출력값 정의](terraform/outputs.tf)
- [Terraform Provider 설정](terraform/provider.tf)
- [Terraform 버전 설정](terraform/versions.tf)
- [Terraform 변수 설정 예시](terraform/terraform.tfvars.example)

#### 14.4 서버별 서비스 설정

- [Nginx 기본 설정](config/nginx/nginx.conf)
- [Nginx 부하 분산 설정](config/nginx/delivery-monitor.conf)
- [Gunicorn 서비스 설정](config/gunicorn/delivery-monitor.service)
- [PostgreSQL 서비스 설정](config/postgresql/delivery-monitor.conf)
- [PostgreSQL 접근 제어 설정](config/postgresql/pg_hba.conf)
- [Redis 서비스 설정](config/redis/delivery-monitor.conf)
- [Prometheus 모니터링 설정](config/prometheus/prometheus.yml)

#### 14.5 자동 배포 및 재현성 검증

- [자동 배포 스크립트](scripts/deploy.ps1)
- [통합 검증 스크립트](scripts/verify.ps1)
- [삭제된 VM 정리 스크립트](scripts/cleanup-destroyed.ps1)
- [서버별 설치 스크립트](scripts/provision/)
- [전체 인프라 삭제 결과](evidence/terraform/full_destroy_result.txt)
- [최초 인프라 재구축 시도 결과](evidence/terraform/full_rebuild_result.txt)
- [문제 해결 후 인프라 재구축 결과](evidence/terraform/full_rebuild_retry_result.txt)
- [재구축 이후 통합 검증 결과](evidence/terraform/rebuild_integration_verification.txt)
- [재구축 이후 데이터 무결성 검증](evidence/terraform/rebuild_data_integrity.txt)

#### 14.6 성능 및 확장성 검증

- [k6 부하 테스트 코드](tests/performance/load_test.js)
- [전체 부하 테스트 결과](evidence/performance/)
- [50 RPS 초기 목표 성능 검증](evidence/performance/load_50rps.txt)
- [500 RPS 트래픽 증가 검증](evidence/performance/load_500rps.txt)
- [500 RPS 성능 개선 이후 결과](evidence/performance/load_500rps_after.txt)
- [1000 RPS 부하 테스트 결과](evidence/performance/load_1000rps.txt)
- [1500 RPS 부하 테스트 결과](evidence/performance/load_1500rps_after.txt)
- [2000 RPS 내부 부하 테스트 개선 전](evidence/performance/internal/load_2000rps_internal.txt)
- [2000 RPS 내부 부하 테스트 개선 후](evidence/performance/internal/load_2000rps_internal_tuning3.txt)
- [2000 RPS 외부 부하 테스트 최종 결과](evidence/performance/load_2000rps_external_tuning3.txt)

#### 14.7 가용성 및 백업·복구 검증

- [애플리케이션 서버 장애 대응 결과](evidence/availability/failover_test.txt)
- [인프라 재구축 이후 데이터 무결성 검증](evidence/terraform/rebuild_data_integrity.txt)

백업 및 복구의 세부 수행 과정과 실행 화면은 최종 보고서
및 추가 증빙 보고서에 포함하였다.

#### 14.8 보안 및 Policy as Code 검증

- [Terraform 최종 유효성 검사](evidence/security/final_terraform_validation.txt)
- [TFLint 정적 분석 결과](evidence/security/tflint_result.txt)
- [TFLint 설정 파일](terraform/.tflint.hcl)
- [OPA 정책 정의 코드](policies/terraform.rego)
- [OPA 정책 단위 테스트 코드](policies/terraform_test.rego)
- [OPA 정책 검증 스크립트](scripts/check-policy.ps1)
- [OPA 정책 단위 테스트 결과](evidence/security/policy_test_result.txt)
- [실제 인프라 정책 검증 결과](evidence/security/policy_check_result.txt)
- [민감정보 제외 설정](.gitignore)
- [민감정보 제외 설정 검증 결과](evidence/security/gitignore_verification.txt)

#### 14.9 추가 실행 화면 및 증빙 보고서

- [웹 서비스 실제 실행 화면 및 추가 스크린샷](evidence/supplementary_evidence/웹%20구현%20실제%20실헹화면%20스크린샷%20및%20추가%20스크린샷.pdf)
- [증빙 보고서 2 - 단계별 부하 실험 및 Prometheus 모니터링](evidence/supplementary_evidence/증거화면캡쳐%20및%20백업%20보고서_2.pdf)
- [증빙 보고서 3 - 고부하 실험 및 병목 분석과 성능 개선](evidence/supplementary_evidence/증거화면캡쳐%20및%20백업%20보고서_3.pdf)
- [증빙 보고서 4 - Terraform 구축 및 재현성 검증](evidence/supplementary_evidence/증거화면캡쳐%20및%20백업%20보고서_4.pdf)

#### 14.10 시나리오별 검증 문서

- [S1 - 애플리케이션 서버 장애 대응](scenarios/S1-failover.md)
- [S2 - 사용자 및 요청량 10배 증가](scenarios/S2-growth.md)

#### 14.11 AI 활용 및 외부 소프트웨어

- [AI 활용 기록 및 검증 과정](ai-log.md)
- [외부 소프트웨어 및 오픈소스 라이선스](THIRD_PARTY.md)

---



단국대학교 컴퓨터공학과



32224912 한지수



2026학년도 2학기 인프라구축 및 설계 기말 프로젝트


---

## GitHub Repository

- Public Repository: https://github.com/jisooHan-08/delivery-monitor

