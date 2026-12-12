# THIRD_PARTY



## 외부 소프트웨어 및 오픈소스 라이선스 정보



## 1. 프로젝트 정보



| 항목 | 내용 |

|---|---|

| 프로젝트명 | Delivery Monitor |

| 과목 | 인프라구축 및 설계 |

| 학번 | 32224912 |

| 이름 | 한지수 |



## 2. 문서 작성 목적



본 문서는 Delivery Monitor 프로젝트에서 사용한

외부 소프트웨어, 오픈소스 라이브러리 및 개발 도구의

출처와 라이선스 정보를 명시하기 위해 작성하였다.



프로젝트에서는 클라우드 인프라 구축, 웹 서비스 구현,

데이터 저장 및 캐싱, 부하 분산, 모니터링,

성능 검증 및 인프라 정책 검증을 위해

다양한 외부 소프트웨어를 활용하였다.



각 소프트웨어의 저작권은 해당 개발자 및

저작권자에게 있으며, 해당 라이선스 조건을 따른다.



## 3. 클라우드 및 인프라 구축 기술



| 소프트웨어 | 사용 버전 | 라이선스 | 사용 목적 |

|---|---|---|---|

| Solid Cloud | 학교 제공 환경 | 서비스 이용 조건에 따름 | 클라우드 가상 머신 및 네트워크 환경 |

| Apache CloudStack | 제공 환경 버전 | Apache License 2.0 | 클라우드 인프라 관리 및 API 연동 |

| Terraform | 1.16.2 | Business Source License 1.1 | Infrastructure as Code 기반 인프라 구축 |

| CloudStack Terraform Provider | 0.7.0 | MPL 2.0 | Terraform과 CloudStack API 연동 |

| Ubuntu Linux | 24.04 LTS | 구성 패키지별 상이 | 서버 운영체제 |

| OpenSSH | 설치 환경 버전 | BSD 계열 등 | 원격 서버 접속 및 파일 전송 |



### 공식 출처



- Solid Cloud: 학교에서 제공한 클라우드 실습 환경

- Apache CloudStack: https://cloudstack.apache.org/

- Terraform: https://developer.hashicorp.com/terraform

- CloudStack Terraform Provider:

&#x20; https://registry.terraform.io/providers/cloudstack/cloudstack/latest

- Ubuntu: https://ubuntu.com/

- OpenSSH: https://www.openssh.com/



## 4. 애플리케이션 및 백엔드 기술



| 소프트웨어 | 사용 버전 | 라이선스 | 사용 목적 |

|---|---|---|---|

| Python | Python 3 | PSF License | 백엔드 및 이상 탐지 로직 구현 |

| Flask | 3.1.2 | BSD-3-Clause | 웹 애플리케이션 및 REST API 구현 |

| Gunicorn | 23.0.0 | MIT | WSGI 애플리케이션 서버 |

| psycopg2-binary | 2.9.10 | LGPL 계열 및 예외 조항 | PostgreSQL 데이터베이스 연동 |

| redis-py | 5.2.1 | MIT | Redis 캐시 서버 연동 |

| prometheus-client | 0.21.1 | Apache License 2.0 | 애플리케이션 메트릭 수집 및 제공 |

| python-dotenv | 1.0.1 | BSD-3-Clause | 환경변수 기반 설정 관리 |



### 공식 출처



- Python: https://www.python.org/

- Flask: https://flask.palletsprojects.com/

- Gunicorn: https://gunicorn.org/

- psycopg2: https://www.psycopg.org/

- redis-py: https://github.com/redis/redis-py

- prometheus-client: https://github.com/prometheus/client_python

- python-dotenv: https://github.com/theskumar/python-dotenv



### 관련 프로젝트 파일



- [Python 의존성 목록](app/requirements.txt)

- [Flask 애플리케이션](app/app.py)

- [데이터베이스 연동 코드](app/database.py)

- [배송 이상 탐지 코드](app/detector.py)

- [Gunicorn 서비스 설정](config/gunicorn/delivery-monitor.service)



Python 라이브러리의 직접 의존성 및 버전은

app/requirements.txt에 명시하였다.



## 5. 데이터베이스, 캐시 및 부하 분산 기술



| 소프트웨어 | 사용 버전 | 라이선스 | 사용 목적 |

|---|---|---|---|

| PostgreSQL | 16.x | PostgreSQL License | 배송 정보 및 배송 이력 저장 |

| Redis Server | 7.0.15 | BSD-3-Clause | 조회 결과 캐싱 및 데이터베이스 부하 감소 |

| Nginx | 설치 환경 버전 | BSD-2-Clause | HTTP 요청 분산 및 장애 대응 |



### 공식 출처



- PostgreSQL: https://www.postgresql.org/

- PostgreSQL License: https://www.postgresql.org/about/licence/

- Redis: https://redis.io/

- Redis 라이선스 안내: https://redis.io/legal/licenses/

- Nginx: https://nginx.org/

- Nginx License: https://nginx.org/LICENSE



### 관련 프로젝트 파일



- [데이터베이스 초기화 SQL](app/init.sql)

- [PostgreSQL 서비스 설정](config/postgresql/delivery-monitor.conf)

- [PostgreSQL 접근 제어 설정](config/postgresql/pg_hba.conf)

- [Redis 서비스 설정](config/redis/delivery-monitor.conf)

- [Nginx 기본 설정](config/nginx/nginx.conf)

- [Nginx 부하 분산 설정](config/nginx/delivery-monitor.conf)



## 6. 모니터링 및 성능 검증 기술



| 소프트웨어 | 사용 버전 | 라이선스 | 사용 목적 |

|---|---|---|---|

| Prometheus | 설치 환경 버전 | Apache License 2.0 | 서비스 상태 및 성능 지표 수집 |

| Prometheus Node Exporter | 설치 환경 버전 | Apache License 2.0 | 서버별 CPU, 메모리, 네트워크 및 디스크 지표 수집 |

| Grafana k6 | 설치 환경 버전 | AGPL-3.0 | 단계별 부하 테스트 및 성능 검증 |



### 공식 출처



- Prometheus: https://prometheus.io/

- Prometheus Source: https://github.com/prometheus/prometheus

- Node Exporter: https://github.com/prometheus/node_exporter

- Grafana k6: https://grafana.com/oss/k6/

- k6 Source: https://github.com/grafana/k6



### 관련 프로젝트 파일



- [Prometheus 설정](config/prometheus/prometheus.yml)

- [k6 부하 테스트 코드](tests/performance/load_test.js)

- [성능 검증 결과](evidence/performance/)

- [가용성 검증 결과](evidence/availability/)



## 7. 정적 분석 및 정책 검증 기술



| 소프트웨어 | 사용 버전 | 라이선스 | 사용 목적 |

|---|---|---|---|

| TFLint | 0.66.0 | MPL 2.0 | Terraform 코드 정적 분석 |

| Open Policy Agent | 1.23.0 | Apache License 2.0 | 인프라 정책 정의 및 검증 |

| Rego | Rego v1 | OPA 프로젝트 라이선스에 따름 | Policy as Code 정책 작성 |

| Git | 2.54.x | GPL-2.0 계열 | 소스코드 관리 및 제외 파일 검증 |



### 공식 출처



- TFLint: https://github.com/terraform-linters/tflint

- Open Policy Agent: https://www.openpolicyagent.org/

- OPA Source: https://github.com/open-policy-agent/opa

- Git: https://git-scm.com/



### 관련 프로젝트 파일



- [TFLint 설정](terraform/.tflint.hcl)

- [Terraform 정책 코드](policies/terraform.rego)

- [Terraform 정책 테스트 코드](policies/terraform_test.rego)

- [정책 검증 스크립트](scripts/check-policy.ps1)

- [정적 분석 및 정책 검증 결과](evidence/security/)

- [제외 파일 설정](.gitignore)



## 8. 자동 배포 및 운영 지원 기술



| 소프트웨어 | 사용 버전 | 라이선스 | 사용 목적 |

|---|---|---|---|

| Windows PowerShell | Windows 제공 버전 | Microsoft 소프트웨어 사용 조건 | 인프라 자동 배포 및 통합 검증 |

| GNU Bash | Ubuntu 제공 버전 | GPL-3.0 계열 | 서버별 패키지 설치 및 서비스 설정 |

| systemd | Ubuntu 제공 버전 | LGPL-2.1 계열 등 | 서버별 서비스 실행 및 상태 관리 |

| curl | 설치 환경 버전 | curl License | HTTP 요청 및 서비스 상태 확인 |

| Pandoc | 설치 환경 버전 | GPL-2.0-or-later | 최종 보고서 Markdown 변환 |



### 공식 출처



- PowerShell: https://learn.microsoft.com/powershell/

- GNU Bash: https://www.gnu.org/software/bash/

- systemd: https://systemd.io/

- curl: https://curl.se/

- Pandoc: https://pandoc.org/



### 관련 프로젝트 파일



- [자동 배포 스크립트](scripts/deploy.ps1)

- [통합 검증 스크립트](scripts/verify.ps1)

- [잔존 VM 제거 스크립트](scripts/cleanup-destroyed.ps1)

- [서버별 설치 스크립트](scripts/provision/)



## 9. 프론트엔드 구현 기술



웹 서비스의 사용자 인터페이스는

HTML, CSS 및 JavaScript를 기반으로 구현하였다.



HTML, CSS 및 JavaScript는 웹 표준 기술이며,

언어 및 표준 자체를 외부 소프트웨어 라이브러리와

동일한 방식으로 분류하지 않는다.



### 관련 프로젝트 파일



- [HTML 템플릿](app/templates/index.html)

- [CSS 스타일시트](app/static/style.css)

- [JavaScript 코드](app/static/dashboard.js)



### 참고 출처



- MDN Web Docs: https://developer.mozilla.org/

- W3C: https://www.w3.org/



## 10. 생성형 AI 활용



| 항목 | 내용 |

|---|---|

| 서비스명 | ChatGPT |

| 제공 기관 | OpenAI |

| 활용 목적 | 실험 결과 정리 및 시각화, 시스템 동작 과정 도식화, 기술적 오류 분석 및 검증 지원 |

| 이용 조건 | OpenAI 서비스 이용약관에 따름 |



공식 출처:



- OpenAI: https://openai.com/

- ChatGPT: https://chatgpt.com/

- OpenAI 이용약관: https://openai.com/policies/terms-of-use/



AI 활용 과정에서 발생한 오류와 수정 및 검증 과정은

별도의 ai-log.md 문서에 정리하였다.



관련 문서:



- [AI 활용 기록 및 검증 보고서](ai-log.md)



## 11. 라이선스 및 외부 소프트웨어 관리



본 프로젝트에서 사용한 외부 소프트웨어 및

오픈소스 라이브러리의 저작권은

각 소프트웨어의 개발자 및 저작권자에게 귀속된다.



외부 소프트웨어는 해당 라이선스 및 이용 조건에 따라

사용하며, 공식 프로젝트의 라이선스 문서를 우선한다.



Python 라이브러리의 버전은 requirements.txt를 통해

관리하고, Terraform Provider의 버전 정보는

Terraform 설정 파일 및 Lock 파일을 통해 관리한다.



### 관련 파일



- [Python 라이브러리 버전](app/requirements.txt)

- [Terraform 버전 및 Provider 요구사항](terraform/versions.tf)

- [Terraform Provider 설정](terraform/provider.tf)

- [Terraform Provider Lock 파일](terraform/.terraform.lock.hcl)



운영체제 패키지 관리자를 통해 설치한 소프트웨어는

설치 시점과 패키지 저장소 상태에 따라

세부 버전이 달라질 수 있다.



따라서 세부 버전이 확인되지 않은 소프트웨어는

설치 환경 버전 또는 운영체제 제공 버전으로 표기하였다.



Redis Server와 같이 릴리스에 따라 라이선스가 변경된

소프트웨어는 실제 설치 버전의 라이선스를 기준으로 한다.



본 문서는 프로젝트의 주요 직접 사용 소프트웨어를

대상으로 작성하였으며, 모든 간접 의존성과

운영체제 내부 패키지를 열거한 것은 아니다.



외부 소프트웨어의 바이너리, 가상환경 및

Terraform Provider 실행 파일은 제출 대상에서 제외하고,

설치 및 실행에 필요한 소스코드와 설정 파일을 제공한다.



API 인증정보, SSH 개인키, 서비스 비밀번호,

Terraform State 등 민감정보는 제출 대상에서 제외한다.



---



단국대학교 컴퓨터공학과



32224912 한지수



2026학년도 2학기 인프라구축 및 설계 기말 프로젝트

