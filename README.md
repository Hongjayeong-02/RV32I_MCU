# PROJ2 : RV32I MCU — RTL to GDS

직접 설계한 RV32I 5단 파이프라인 CPU + UART V4 + GPIO / Timer / TEST 를 묶은 MCU (목표 약 3만 instance).
설계 사양 : Claude Docs "UART V4 MCU (RV32I) 설계 사양서" Rev 1.2. 폴더 구조는 PROJ1 과 같다.

사용 도구 : Xcelium · Genus · Conformal · Innovus · Tempus · Voltus · Virtuoso · PVS (GPDK045)

## 한눈에 보기

| 단계 | 결과 | 자세히 |
|---|---|---|
| RTL 검증 | SoC 67 PASS · mutation 21 종 : 16 종 검출 (빈틈 1 종은 `t11_irq_csr` 로 보강), 5 종은 등가 (RTL 을 읽고 판정) | [TB 신뢰성](#tb-신뢰성--mutation) |
| 합성 | 칩 27,284 inst · slack +1.717 ns @10 ns | [진행 상황](#진행-상황) |
| P&R | die 1000 × 1000 µm · PAD 22 + corner 4 · DRC 0 | [M5 결과](#m5-칩-레벨-결과와-판단) |
| CTS (v2p05) | slew 위반 11,279 → 0 · clock 지연 −37 % | [v2p05](#v2p05--cts-slew-수정과-sign-off-재실행) |
| Sign-off STA (v2p05) | Tempus setup +1.213 / hold +0.010 ns · CDC +8.229 ns · 위반 0 | [v2p05](#v2p05--cts-slew-수정과-sign-off-재실행) |
| hold ECO (v2p06) | derate ±5 % 에서 hold −0.004 → 0.000 ns (위반 4 → 0) · `CLKBUFX2` 4 개 추가 | [v2p06](#v2p06--hold-eco-와-flat-ocv-derate) |
| LEC | 합성 ↔ P&R 10,863 Equivalent (v2p05) | [v2p05](#v2p05--cts-slew-수정과-sign-off-재실행) |
| GLS | post-route SS / FF : halt@41501 = RTL · SDFINF 0 | [v2p05 · v2p06](#v2p05--cts-slew-수정과-sign-off-재실행) |
| static IR (Voltus) | VSS max 2.262 mV (threshold 90 mV) | [v2p05](#v2p05--cts-slew-수정과-sign-off-재실행) |
| GDS | merge + SEALRING · LOGO → 1020 × 1020 µm · Stream Out 0 error | [진행 상황](#진행-상황) |
| FPGA (CORE-5300) | 50 MHz WNS +6.528 ns · 보드 콘솔 동작 · 인터럽트 지연 336 ns (시뮬레이션 340 ns) | [FPGA](#fpga-core-5300) |

> [!NOTE]
> 남은 것 : PVS DRC METAL4 124 + 6 (PAD ring) · soft_check 1,000 + 1 (기판), LVS 는 core 소자 일치 · PAD 경계 MISMATCH (v2p05).
> v2p06 은 LEC · PVS · GDS 를 다시 돌리지 않았다.

## 목차

- [폴더 구조와 실행 명령](#폴더-구조와-실행-명령)
- [진행 상황 (단계별 전체 표)](#진행-상황)
- [TB 신뢰성 : mutation](#tb-신뢰성--mutation)
- [M4 에서 생긴 문제와 결정](#m4-에서-생긴-문제와-결정)
- [M5 칩 레벨 결과와 판단 (PVS DRC 포함)](#m5-칩-레벨-결과와-판단)
- [fmax 탐색](#fmax-탐색-같은-rtl-클럭-목표만-변경)
- [Clock gating](#clock-gating-core-mcu_top-10-ns)
- [데모 칩 (UART 콘솔 펌웨어)](#데모-칩-uart-콘솔-펌웨어)
- [v2p05 : CTS slew 수정과 sign-off 재실행](#v2p05--cts-slew-수정과-sign-off-재실행)
- [v2p06 : hold ECO 와 flat OCV derate](#v2p06--hold-eco-와-flat-ocv-derate)
- [FPGA (CORE-5300)](#fpga-core-5300)

## 폴더 구조와 실행 명령

<details>
<summary>폴더 구조</summary>

```
PROJ2/
├── proj2_make/TOP/
│   ├── RTL/MCU_V1/           RTL (rv32_* = CPU, mcu_* = SoC, mcu_chip_top = PAD 14 개 + mcu_top), uart_v4/ = UART 레포 고정 복사 (SOURCE.md)
│   ├── SIM/
│   │   ├── sim_env.sh        경로 · 파일 목록 (세 스크립트 공용)
│   │   ├── TESTBENCH/        tb_rv32_* (모듈), tb_rv32_core (코어), tb_mcu (SoC)
│   │   ├── PROG/<test>/      rv32_rom.v · expected.hex/.trace (ISS) · rom.bin · prog.dump
│   │   ├── FUNCTION/         run_m1.sh  : leaf 모듈 7 개
│   │   ├── REGRESS/          run_core.sh : 코어 126 run / run_mcu.sh : SoC 67 개
│   │   └── GLS/              run_gls.sh : post-route GLS (P&R netlist + SDF, SS/FF), "chip" 인자 = 칩 레벨 (PAD 모델)
│   ├── SYN/
│   │   ├── cons/             mcu_top_10ns.sdc, mcu_chip_top_10ns.sdc (M5), rv32_ram_10ns.sdc
│   │   ├── script/           run_syn_mcu_10ns.tcl (M4), run_syn_chip_10ns.tcl (M5, PAD lib), run_ram_sweep.csh (M0)
│   │   └── report_*/         결과
│   ├── APR/
│   │   ├── scripts/          블록 (M4) : Innovus 0~5 단계 (UART V4 흐름), 6_EcoDrc.tcl, make_pdk_setup.sh
│   │   └── scripts_chip/     칩 (M5) : PAD ring (mcu_chip.io, respace_chip.tcl), 0~5 단계, stream_pdkmap_chip.tcl
│   ├── LEC/                  make_lec_pkg.sh (블록), make_lec_pkg_chip.sh (칩) : Conformal 서버로 옮길 LEC 패키지
│   ├── MERGE/                칩 GDS merge (M5-5) : mcu_logo.il, mcu_final.il (SEALRING · LOGO · 최종 셀)
│   └── FPGA/                 같은 RTL 을 CORE-5300 (XC7Z010) 보드에 : wrapper · XDC · PS relay · 보드 속도 TB (FPGA/README.md)
└── TOOLS/                    서버 밖에서 실행 (RISC-V gcc, python3)
    ├── rv32_iss.py           golden model (commit trace)
    ├── check_replay.py       SoC 주변장치 테스트 검사 (RTL 인터럽트 시점 · MMIO 값만 받아 ISS 재실행)
    ├── build_prog.py         tests/ → SIM/PROG/ (+ --riscv-tests)
    ├── tests/ sw/            테스트 프로그램, crt0 · trap · link.ld · mcu.h
    └── riscv_tests_env/      riscv-tests 를 이 메모리 맵에서 돌리는 env
```

</details>

<details>
<summary>실행 명령 (서버, Xcelium · Genus)</summary>

```
cd proj2_make/TOP/SIM/FUNCTION ; bash run_m1.sh              # leaf 모듈
cd proj2_make/TOP/SIM/REGRESS  ; bash run_core.sh [quick]    # 코어 (wait 0/1)
cd proj2_make/TOP/SIM/REGRESS  ; bash run_mcu.sh  [quick]    # SoC
cd proj2_make/TOP/SYN          ; genus -files script/run_syn_mcu_10ns.tcl -log log/syn_mcu_10ns
cd proj2_make/TOP/APR/scripts  ; bash make_pdk_setup.sh       # 1 회 : UART V4 스크립트에서 PDK 경로 추출
cd proj2_make/TOP/APR/work     ; innovus -files ../scripts/run_all.tcl -log ../log/apr_u60
cd proj2_make/TOP/APR/work     ; innovus -files ../scripts/6_EcoDrc.tcl -log ../log/eco_drc   # 남은 route DRC 수정
cd proj2_make/TOP/LEC          ; bash make_lec_pkg.sh         # → Conformal 서버에서 TOP/SYN/rtl2gate_pkg.do, syn2pnr.do
cd proj2_make/TOP/SIM/GLS      ; bash run_gls.sh prep ; bash run_gls.sh run   # 결과 gls_results.txt
# M5 칩 레벨
cd proj2_make/TOP/SIM/REGRESS  ; bash run_mcu.sh quick chip   # PAD 우회 RTL, mcu_top 과 trace 동일해야 함
cd proj2_make/TOP/SYN          ; genus -files script/run_syn_chip_10ns.tcl -log log/syn_chip_10ns
cd proj2_make/TOP/APR/scripts_chip ; bash make_pdk_setup_chip.sh   # 1 회 : UART V3 PADALL 스크립트에서 PDK 경로 추출
cd proj2_make/TOP/APR/work_chip    ; innovus -files ../scripts_chip/run_all_chip.tcl -log ../log/apr_chip
cd proj2_make/TOP/LEC          ; bash make_lec_pkg_chip.sh
cd proj2_make/TOP/SIM/GLS      ; bash run_gls.sh prep chip ; bash run_gls.sh run chip   # 결과 chip/gls_results.txt
# 데모 (UART 콘솔 펌웨어 d01_demo, tb_mcu_demo 가 터미널)
cd proj2_make/TOP/SIM/REGRESS  ; bash run_demo.sh ; bash run_demo.sh chip   # 콘솔 = PROG/d01_demo/console.golden
setenv MCU_PROG d01_demo   # (tcsh) 합성 · LEC 패키지가 이 ROM 을 쓴다. 기존 칩 결과는 먼저 다른 이름으로 옮겨 둘 것
cd proj2_make/TOP/SIM/GLS      ; bash run_gls.sh prep chip demo ; bash run_gls.sh run chip demo   # 결과 chip/gls_demo_results.txt
# GDS : Innovus 에서 source ../scripts_chip/stream_pdkmap_chip.tcl → Virtuoso Stream In 3 회
#       (design → 표준셀 → IO) → CIW load "MERGE/mcu_final.il" → Stream Out → PVS DRC
#       (v2p05 : strmin ×3 → virtuoso -nograph -replay (mcu_logo · mcu_final) → strmout, GUI 없이 같은 결과)
# CTS slew 수정 run (v2p03 PlaceOpt 부터)
cd proj2_make/TOP/APR/work_chip_v2p05 ; innovus -files ../scripts_chip/run_v2p05_cts.tcl -log ../log/v2p05_cts
cd proj2_make/TOP/APR/work_chip_v2p05 ; tempus -files ../scripts_chip/sta_tempus_chip.tcl   # 끝나면 exit
cd proj2_make/TOP/SIM/GLS      ; bash run_gls_v2p05.sh       # 결과 chip_v2p05/gls_results.txt
cd proj2_make/TOP/LEC          ; bash make_lec_pkg_chip_v2p05.sh   # golden = netlist_chip_10ns_v2p03 (P&R 이 읽은 netlist)
# v2p06 : hold ECO (v2p05 DB 복원, derate 0.95 / 1.05 에서 optDesign -postRoute -hold) → Tempus derate 스윕 → GLS
cd proj2_make/TOP/APR/work_chip_v2p06 ; innovus -nowin -files ../scripts_chip/run_v2p06_eco.tcl -log ../log/apr_chip_v2p06b_eco
cd proj2_make/TOP/APR/work_chip_v2p06 ; tempus -files ../scripts_chip/sta_derate_mcu.tcl -log tempus_derate.log   # 결과 rpt_derate/
cd proj2_make/TOP/APR/work_chip_v2p05 ; tempus -files ../scripts_chip/sta_hold4_mcu.tcl -log tempus_hold4.log     # ECO 전 hold 위반 경로, 결과 rpt_hold4/
cd proj2_make/TOP/SIM/GLS      ; bash run_gls_v2p06.sh       # 결과 chip_v2p06/gls_results.txt
```

서버에 python3 가 없으면 주변장치 테스트 (p*) 는 trace / event 파일을 `PROG/<t>/replay.md5` 와 비교한다
(replay PASS 를 확인한 실행과 바이트가 같으면 MD5OK).

</details>

## 진행 상황

요약은 위 "한눈에 보기". 아래는 단계별 전체 표이다.

<details>
<summary>전체 표 (30 행)</summary>

| 단계 | 내용 | 상태 |
|---|---|---|
| M0 | RAM 단독 합성 sweep → 1 KB (15,226 inst, slack +2.458 ns @10 ns) | 완료 |
| M1 | leaf 모듈 + 5단 파이프라인, ISS commit trace 비교 | Xcelium PASS |
| M2 | CSR · 예외 · 인터럽트 · mret, riscv-tests 52 개 | Xcelium 124 run PASS |
| M3 | mcu_top : dbus · APB 브리지 · GPIO · Timer · TEST · UART V4 | Xcelium 65 PASS (p* replay MD5OK) |
| M4 | 합성 v2 : 27,361 inst (seq 10,857), slack +1.824 ns @10 ns (forwarding 사전 계산으로 +0.602 ns) | 완료 |
| M4 | LEC RTL ↔ 합성 (Genus 가 쓴 fv flow, 계층 비교) | PASS |
| M4 | P&R v2 : DRC 0 · connectivity 0, setup +1.553 / hold +0.005 ns, density 약 65 % | 완료 |
| M4 | LEC 합성 ↔ P&R : DFF 10,857 + PO 6 Equivalent | PASS |
| M4 | post-route GLS (p03_uart, SS max / FF min SDF) : halt@41501 = RTL, SDF 에러 0, 타이밍 위반 0 | PASS |
| M5-1 | mcu_chip_top (PADDI 8 · PADDO 6), PAD 우회 RTL 13 개 : trace · event 가 mcu_top 과 바이트 단위 동일 | PASS |
| M5-2 | 칩 합성 : 27,284 inst (seq 10,857), PAD 14 preserve, slack +1.717 ns, 출력 PAD 경로 +4.661 ns | 완료 |
| M5-3 | 칩 P&R v2 : die 1000 × 1000 µm, PAD 22 + corner 4, density 약 52 %, 신호 배선 Metal5 까지, DRC 0, setup +1.174 / hold +0.009 ns (I/O +4.099 / +0.323) | 완료 (PAD ring 전원 connectivity info 12 → 아래) |
| M5-4 | LEC RTL ↔ 칩 합성 (계층, 24 모듈 EQ) · 칩 합성 ↔ 칩 P&R v2 (DFF 10,857 + PO 6 EQ) | PASS |
| M5-4 | 칩 GLS v2 (p03_uart, PAD 모델, SS / FF) : halt@41501 = RTL, SDF 에러 0 / SDFINF 0, 위반은 CDC 동기화기 1단 4 건뿐 | PASS |
| M5-5 | GDS merge (Virtuoso, Stream In 3 회 0 error) + SEALRING · LOGO → 최종 칩 1020 × 1020 µm, Stream Out 0 error | 완료 |
| M5-5 | PVS DRC (UART V3 와 같은 rule deck) : v1 1,254 건 → v2 1,131 건, 남은 것은 PAD ring Metal4 와 기판 soft check 뿐 (아래) | 완료 |
| M5-6 | Tempus sign-off STA (SI on, SPEF 99.96 %) : setup +1.166 / hold +0.009 ns, CDC +8.170 ns, 위반 0 · untested 전부 SDC 의도 ([`signoff/`](proj2_make/TOP/APR/signoff)) | PASS |
| M5-6 | static IR (Voltus) : Metal8 stripe 15 / 30 / 60 / 120 µm → VSS 2.27 / 2.39 / 2.55 / 2.79 mV (threshold 90 mV), 위반 0 | 완료 |
| M5-7 | fmax 탐색 : 칩 P&R 3 ns 목표 → reg2reg −44 ps (5 path) · max_tran 3 net만 남음, 약 330 MHz 까지 구조적 여유 (아래 "fmax 탐색") | 미달 (기록) |
| M5-7 | clock gating (core) : flop 98.6 % 게이팅, 펌웨어 activity 기준 전력 −67 % · 면적 −13 %, LEC PASS · GLS PASS (아래 "Clock gating") | 완료 |
| TB | mutation 21 종 (RTL 버그 주입) : 미검출 6 종 분석 → 실제 빈틈 1 종 (인터럽트에 걸린 csrw minstret 이 카운터를 써 버림) 은 t11_irq_csr 추가로 검출, 5 종은 중복 로직이라 등가 (아래) | 16 / 16 검출 |
| TB | 오류 응답 경로 `t12_pslverr` : UART V4 가 CFG_BUSY 중 CTRL · BAUDDIV 쓰기를 거절 (PSLVERR) → APB bridge `o_err` → dbus → core `i_dmemErr` → store access fault (mcause 7, mtval = 레지스터 주소) 2 회, 거절된 쓰기는 값 유지, IRQ_EN 은 거절 안 됨. ISS 는 CFG_BUSY 를 모델링하지 않아 `check_replay.py` 가 UART CTRL / BAUDDIV word store 의 cause 7 만 RTL 판정으로 받음 | PASS (replay MD5OK) |
| 데모 | UART 콘솔 펌웨어 (d01_demo) 로 칩 합성 · P&R · LEC · GLS 다시 수행 (아래 "데모 칩") | RTL · LEC · GLS SS PASS, GLS FF 미실시 |
| M5-8 | CTS slew 목표 수정 (v2p04 · v2p05) : SDC `set_clock_transition 0.05` 가 CCOpt 목표로 쓰임 → `target_max_trans 0.1` + `max_fanout 32` → slew 위반 11,279 → 0, clock 지연 −37 % (아래) | 완료 |
| M5-8 | v2p05 sign-off 재실행 : Tempus setup +1.213 / hold +0.010 · GLS SS/FF halt@41501 · LEC 10,863 EQ · PVS DRC v2p03 과 rule 별 동일 | PASS |
| M5-8 | PVS LVS (flat, Virtuoso merge GDS) : schematic 소자 PMOS 113,986 · NMOS 102,175 전부 일치, 불일치는 PAD black box 경계 · 핀 label 뿐 (v2p03 도 같은 구성) | core 일치 |
| M5-9 | hold ECO (v2p06) : flat OCV derate ±5 % 에서 hold −0.004 → 0.000 ns (Innovus, 위반 4 → 0), `CLKBUFX2` 4 개 추가, setup +0.771 ns 그대로 · derate ±10 % 는 hold −0.007 ns 남음 (아래 "v2p06") | 완료 (LEC · PVS · GDS 미실시) |
| M5-9 | v2p06 GLS SS / FF (p03_uart) : halt@41501 = RTL · SDFINF 0 · SS 위반 목록이 v2p05 와 같음 | PASS |
| FPGA | 같은 RTL 을 CORE-5300 (XC7Z010) 에 : 50 MHz WNS +6.528 ns, 보드 콘솔 동작, UART 8.66 µs/bit 실측 ([`FPGA/`](proj2_make/TOP/FPGA)) | 보드 동작 |
| FPGA LAB | 보드 실측 : 인터럽트 지연 336 ns (시뮬레이션 340 ns) · `lat` 24/24 cycles · 버스 오류 PSLVERR → trap 을 ILA 로 캡처 · UART 허용 오차 −4.7 ~ +4.8 % ([`FPGA/LAB.md`](proj2_make/TOP/FPGA/LAB.md)) | 보드 실측 |

</details>

> [!NOTE]
> 검증 범위 : 게이트 레벨은 펌웨어 1 개 (p03_uart : UART 루프백 · 인터럽트 · 타이머) 만 실행했다.
> 나머지 65 개 테스트는 RTL 결과다. ROM 이 netlist 안에 합성되므로 펌웨어를 바꾸면 합성 · P&R 을 다시 해야 한다.
> I/O 타이밍과 PAD 는 M5 에서 칩 SDC (출력 PAD 경로 40 % budget) 와 칩 GLS 로 확인했다. LVS 는 PAD 를 black box 로 두고 flat 으로 돌려
> core 소자 일치까지 확인했다. PAD 경계 · 핀 label 불일치는 UART V3 와 같은 IO 라이브러리 한계다 (아래 "v2p05").

## TB 신뢰성 : mutation

RTL 에 버그를 하나씩 넣고 코어 TB (wait 0/1) · SoC TB 가 FAIL 하는지 본다. 21 종 중 15 종 검출, 6 종 미검출.

<details>
<summary>미검출 변형 판정표 (6 종)</summary>

| 미검출 변형 | 판정 | 근거 |
|---|---|---|
| trap 이 걸린 CSR 명령도 CSR 을 씀 | **실제 빈틈** | mscratch 등은 trap 분기가 먼저라 막히지만 minstret / mcycle 은 따로 쓰는 블록이라 그대로 써짐. 기존 테스트에는 인터럽트가 카운터 쓰기에 걸리는 경우가 없었음 → `t11_irq_csr` 추가 후 검출 |
| EX/MEM 이 MEM/WB 보다 우선하지 않음 | 등가 | EX 의 operand mux 가 selEx 를 먼저 보므로 selWb 의 `~selEx` 는 중복 |
| x0 도 forwarding | 등가 | decoder 가 regWrite 를 이미 rd ≠ 0 으로 막음 |
| load / CSR 결과를 EX/MEM 에서 forwarding | 등가 | 같은 조건이면 load-use stall 이 먼저 걸려 ID/EX 가 bubble 이 되고, 다음 사이클 선택은 다시 계산됨 |
| bubble 에서 selEx 를 안 지움 | 등가 | bubble 은 valid 0 · regWrite 0 · branch 0 이라 operand 값이 어디에도 쓰이지 않음 |
| misaligned jump 도 redirect | 등가 (구조적) | 다음 사이클 MEM 의 예외가 IF/ID/EX 를 모두 flush 하고 mtvec 로 감. 차이는 버려질 fetch 주소뿐 |

</details>

등가 판정은 RTL 을 읽고 내린 것이고 형식 검증으로 증명한 것은 아니다.

## M4 에서 생긴 문제와 결정

<details>
<summary>문제 · 원인 · 조치 표 (5 건)</summary>

| 문제 | 원인 | 조치 |
|---|---|---|
| LEC RTL ↔ 합성 : 단순 flat 비교에서 non-equivalent 9,464 점 | boundary optimization · 순차 상수 제거로 키 포인트 대응이 깨짐 | Genus 가 쓰는 LEC dofile (fv_map, 계층 비교) 사용 → PASS |
| LEC : `pc[1]` not-mapped | Genus 가 PC[1] 을 순차 상수로 제거 (RTL 에선 늘 0 이지만 코드에 안 드러남) | RTL 에서 PC[1:0] = 0 을 명시 (`{..[31:2], 2'b00}`) → 재합성 · 재 P&R |
| P&R 후 Metal1 spacing DRC 1 개 (u_rom) | ecoRoute -fix_drc 로 안 풀림 | 해당 net 2 개 editDelete 후 ecoRoute (6_EcoDrc.tcl) → DRC 0 |
| GLS 첫 실행 FAIL (SDF 에러 0, 위반 0 인데 halt 안 됨) | `saveNetlist -flat` 이름 (`\u_uart/g2717`) 과 `write_sdf` 계층 이름 (`u_uart/g2717`) 불일치 → 블록 안 셀 지연 · 체크가 통째로 빠져 APB 쓰기가 사라지는 race | 계층 netlist (`mcu_top_pnr_hier.v`) 로 GLS, 결과표에 SDFINF 개수 표시 (0 이어야 함). flat netlist 는 LEC 용 |
| GLS Annotation 경고 2,377 개 | `-recrem split` 의 REMOVAL 체크가 셀 모델에 없음 | 개수 확인 : RN flop 2,291 + SN flop 86 = 2,377 → 전부 리셋 해제 체크, 무해 (STA 에서 확인) |

</details>

원인 추적 방법 (GLS) : RTL · SDF 없는 GLS · SDF 있는 GLS 에 같은 probe (리셋, PC) 를 걸어
처음 갈라지는 지점을 찾고, 펌웨어 디스어셈블리로 그 지점의 검사 (BAUDDIV 읽기) 를 확인했다.

## M5 (칩 레벨) 결과와 판단

**블록 vs 칩.** UART V3 PAD 칩은 PAD 82 개가 die 를 정했고 (pad-limited, 1.9 mm, density 0.2 %),
MCU 칩은 PAD 22 개에 코어가 die 를 정한다 (core-limited, 1 mm, density 약 52 %).

<details>
<summary>항목별 판단 표 (8 건)</summary>

| 항목 | 내용 | 판단 |
|---|---|---|
| 칩 P&R connectivity info 12 | PAD 행 안 VDD/VSS 레일 조각 6, corner VDD/VSS 핀 4, VDDIOR/VSSIOR no routing 2 | corner LEF 가 두 변 핀을 별도 PORT 로 두고 L 자 금속은 OBS 라 Innovus 가 못 따라감 (V3 §7.8 과 같음). merge 한 GDS 에서 corner 안 IO ring 금속이 L 자로 이어진 것 확인 → 도구상 판정 |
| setup WNS +1.553 (블록) → +0.772 (칩 v1) → +1.174 (칩 v2) | 같은 로직, 위반 0 | v1 은 density 가 낮아 배선이 길어진 영향으로 추정, v2 는 6 층 via 기둥이 사라지며 개선된 것으로 추정. critical path 비교는 하지 않음 |
| 칩 LEC 1 : `rv32_imm_gen` 단독 NEQ | 경계 최적화로 출력 일부가 상수 → 상위 `rv32_core` 에서 dynamic flattening 후 EQ | M4 와 같음, PASS |
| 칩 GLS 타이밍 위반 4 (SS) | `u_rxFifo.r_wGraySync1_reg[1]` 3, `r_doneSync1_reg[0]` 1 : 두 클럭 edge 가 같은 시각 | Gray 포인터 동기화기 1단, 설계상 허용 (2단이 거름). 다른 위반 0 |
| 칩 GLS 경고 | REMOVAL 2,377 (M4 와 같음), FF corner 입력 PAD `PAD→Y` 음수 지연 → 0 처리 6, `u_bridge` 미연결 출력 포트 1 (P&R 버퍼 포트) | 무해 (칩 LEC PASS) |
| GDS map | Innovus `streamOut` 에 PDK Innovus map 지정 (`stream_pdkmap_chip.tcl`) | V3 에서 map 없이 Metal 이 Via 층으로 들어간 문제 회피 |
| Stream In 대상 라이브러리 | 1 차 시도에서 3 회 모두 V3 라이브러리로 들어감 (GUI Library 칸이 이전 값 유지) | 들어간 셀 1 개 삭제 후 재실행. `mcu_final.il` 이 라이브러리별 셀 존재를 먼저 출력하도록 함 |
| SEALRING 크기 | `mcu_chip_top~>bBox` 가 80 ~ 920 (자기 도형만, PAD · 표준셀 · die 경계 제외) | 배치한 인스턴스 bBox 기준으로 수정. 칩 왼쪽 끝 9.995 는 IO GDS PAD 금속의 −0.005 µm (V3 §7.7 기록과 같음) |

</details>

**PVS DRC (최종 셀 `mcu_chip_final`, SEALRING · LOGO 포함)**

| rule | 칩 v1 | 칩 v2 | UART V3 | 판단 |
|---|---|---|---|---|
| VIAk.X.3 / X.4 (4 종) | 122 | **0** | 0 | 6 층 이상 single-cut via 기둥 금지 (Metal1→6 ~ Metal4→9). rule 이 LEF 에 없어 NanoRoute 가 모름. v1 은 122 건 전부 코어 신호 배선 → v2 에서 `setDesignMode -topRoutingLayer Metal5` (Metal6~9 는 전원망 전용) 로 해결 |
| METAL3.SP.1.6 | 1 | **0** | 0 | 위쪽 PAD 행 경계의 넓은 Metal3 간격, v2 재배선에서 사라짐 |
| METAL4.SP.1.6 | 124 | 124 | 276 | PAD ring (PAD 라이브러리), PAD 수 감소로 줄어듦 |
| METAL4.W.2 | 6 | 6 | 454 | 위와 같음 |
| soft_check_4 | 1,000 (상한) | 1,000 (상한) | 95 | "ptap causing multiple stamped connections to psubstrate" : 칩 전체가 p 기판 하나인데 코어 ptap 은 VSS, IO ptap 은 VSSIOR. deck 에 기판 분리 규칙이 없어 ptap 수에 비례해 나옴 (v1 위치 : 코어 640 · PAD 360). V3 §7.7 의 IO bulk 문제와 같은 원인, 라이브러리 · deck 한계 |
| soft_check_5 | 1 | 1 | 1 | V3 와 같음 |
| LOGO · SEALRING | 0 | 0 | 0 | |

위치 분류 방법 : `-ascii` 결과 DB 의 다각형 첫 꼭짓점을 µm 로 바꿔 코어 (280~740) · core ring 채널 · PAD ring 으로 셌다.
V3 의 DRC 는 칩 본체 (`uart_chip_top_allpad`) 를 top 으로 돌렸고, MCU 는 SEALRING · LOGO 를 감싼 최종 셀로 돌렸다.
PVS 실행 주의 : 서버의 `pvs` 는 시스템 LVM 명령이 먼저 잡힌다 → PVS 설치 경로의 `bin/pvs` 를 직접 쓰고,
Innovus 용 `OA_HOME` 이 잡혀 있으면 `env -u OA_HOME` 으로 뺀다.

## fmax 탐색 (같은 RTL, 클럭 목표만 변경)

sign-off 주파수는 100 MHz(10 ns)로 유지하고, 같은 RTL이 어디까지 빨라질 수 있는지만 본 실험이다.
합성은 `run_syn_mcu_fmax.tcl` / `run_syn_chip_fmax.tcl`, SDC는 `*_fmax.sdc`(CDC `set_max_delay` = 짧은 주기)를 쓴다.
P&R은 칩 스크립트에 `APR_NETLIST` / `APR_SDC`를 넘겨 `work_chip_fmax3` / `work_chip_fmax4`에서 실행했다.

| 목표 주기 | 합성 slack (core) | core 면적 (µm²) | 칩 P&R setup WNS / TNS (위반 path) | hold | max_tran |
|---|---|---|---|---|---|
| 10 ns | +1.824 ns | 110,529 | +1.174 (0) | +0.009 | 0 |
| 7 ns | +1.352 | 110,576 | — | — | — |
| 5 ns | +0.012 | 110,619 | — | — | — |
| 4 ns | +0.003 | 110,815 | −0.015 / −0.015 (reg2reg 1) | +0.009 | 2 net |
| 3 ns | +0.001 | 111,251 | −0.044 / −0.066 (reg2reg 5) | +0.011 | 3 net |
| 2.5 ns | 0 | 112,049 | — | — | — |

- **목표 주기와 실제 결과.** 3 ns 목표 run은 3.044 ns(약 328 MHz)면 통과한다. 4 ns 목표 run은 4.015 ns(약 249 MHz)가 한계다. 목표가 빡빡할수록 합성과 P&R이 더 공격적으로 최적화하고, core 면적 증가는 1.4 % 이내다.
- **합성과 P&R 차이.** 합성 slack 0(3 ns)이 P&R 후 −44 ps가 됐다. 배선 지연이 주기의 약 1.5 %를 먹었다.
- **I/O와 CDC.** 3 ns에서도 R2O +0.119 ns, CDC +1.76 ns로 통과한다. 남은 것은 core reg2reg 5 path와 max_tran 3 net이다.
- **미실시.** ECO(중간점 repeater)나 useful skew로 닫는 작업은 하지 않았다. 모든 timing은 Innovus `timeDesign` 기준이고, 이 run들은 Tempus를 하지 않았다.

## Clock gating (core `mcu_top`, 10 ns)

Genus clock gating 삽입(`run_syn_mcu_cg.tcl`), LEC용 합성(`run_syn_mcu_cg_lec.tcl`) 후 Conformal LEC(RTL ↔ netlist, `-gated_clock`) **PASS, 26 모듈 EQ**. clock gating netlist GLS(p03_uart)도 ALL PASS, halt@41501로 base와 같고, setup은 CLK_SYS +1,995 ps · cg enable +3,398 ps로 위반 0.
전력은 각 netlist를 zero-delay gate-level 시뮬레이션(Xcelium, `-notimingchecks`, 펌웨어 p03_uart)으로 돌려 TCF(`tb_mcu.dut`)를 뽑고, 그 netlist와 TCF로 Genus `report_power`를 했다(`SIM/PWR/base` = `netlist_mcu_10ns`, `SIM/PWR/cg` = `netlist_cg_10`).

| 항목 | base | clock gating | 변화 |
|---|---|---|---|
| 면적 | 110,529 µm² | 96,172 µm² | **−13.0 %** |
| inst / seq | 27,361 / 10,857 | 27,499 / 11,996 | ICG 1,139 개가 seq로 집계 |
| 게이팅된 flop | — | 10,703 / 10,857 (98.6 %) | 제외 154 : enable 없음 112 · bank 너비 부족 40 · 상수 enable 2 |
| 전력 total (SS, 100 MHz) | 2.134 mW | **0.698 mW** | **−67.3 %** |
| register | 1.987 mW | 0.337 mW | −83 % |
| logic | 0.145 mW | 0.117 mW | −19 % |
| clock (ICG) | 0.003 mW | 0.243 mW | ICG 셀이 clock으로 집계 |

- **면적이 준 이유.** flop마다 있던 enable feedback mux가 ICG 하나로 대체됐다.
- **전력이 준 이유.** base 전력의 93 %가 매 cycle 클럭을 받는 register internal 전력이었다. 게이팅이 이 부분을 끊었다.
- **한계.** 합성 netlist라 ideal clock 기준이고, clock tree 전력은 포함하지 않았다. activity는 펌웨어 1 개다. UART 대기가 긴 펌웨어라 절감이 크게 나왔을 수 있다. 기본 activity 가정으로는 −72.5 %로 실제보다 낙관적이었다. clock gating netlist의 P&R은 하지 않았다.

## 데모 칩 (UART 콘솔 펌웨어)

`TOOLS/tests/d01_demo.c` : UART 로 명령 (`help` · `led <hex>` · `sw` · `stat` · `exit`) 을 받아 답하는 펌웨어.
RX 는 인터럽트로 ring buffer 에 받고, 타이머 인터럽트로 tick 을 세고, GPIO_IN[3] 상승 에지를 버튼 인터럽트로 받는다.
`SIM/TESTBENCH/tb_mcu_demo.v` 가 보드 역할 : host 터미널 (8N1, bit = 16 × (BAUDDIV+1) clk_uart 를 세서 정확히 맞춤),
스위치 5 고정, `stat` 직전 버튼 1 회. 받은 글자를 콘솔 파일로 쓰고 골든과 바이트 단위로 비교 (D4).
기존 `tb_mcu` 는 UART 가 루프백이라 이 펌웨어를 돌릴 수 없어 `run_mcu.sh` 는 `d*` 를 건너뛴다.

```
RV32I MCU demo (UART V4 + 5-stage core)
> help
help | led <hex> | sw | stat | exit
> led a
led=a
> sw
sw=5
> hello
?
> stat
cycle=0001352f instret=000084cb tick=0031 btn=01
> exit
bye
```

ROM 이 netlist 안에 합성되므로 펌웨어를 바꾸면 칩 flow 전체를 다시 돈다 (칩 v2 결과는 `*_v2p03` 으로 보관).

| 단계 | 칩 v2 (p03_uart) | 데모 칩 (d01_demo) |
|---|---|---|
| ROM | 1,372 B | 2,680 B (670 word) |
| 합성 | 27,284 inst · seq 10,857 · slack +1.717 ns | 29,470 inst · seq 10,861 · slack +1.747 ns |
| P&R (setup / hold) | +1.174 / +0.009 ns · DRC 0 | **+0.426** / +0.006 ns · DRC 0 · route 54 분 |
| LEC | RTL↔합성 PASS · 합성↔P&R 10,863 EQ | RTL↔합성 PASS (24 모듈) · 합성↔P&R 10,867 EQ |
| GLS SS (max SDF) | halt@41501 = RTL | 콘솔 199 B = RTL 골든 · halt@126885 = RTL · SDFINF 0 · 위반 3 (Gray sync 1 단) |
| GLS FF (min SDF) | PASS | **미실시** (아래) |

- **setup 여유 감소 원인** : critical path 가 `r_exmemAddr` → ROM 데이터 포트 → `r_memwbData`.
  펌웨어가 `.rodata` 문자열 · hex 표를 `lb` 로 ROM 에서 읽는 MEM 단계 경로이고, ROM 이 670 word 로 커져 case mux 가 깊어졌다.
  실제 칩이라면 ROM 매크로나 레지스터 출력 동기 ROM 을 쓸 자리.
- **seq +4** : p03 ROM 에서 늘 상수였던 명령어 비트를 받는 flop 을 Genus 가 지웠다가, 데모 ROM 에선 비트가 바뀌어 남은 것으로 본다 (추정). LEC 의 DFF 수 변화와 일치.
- **TB race (고친 것)** : 처음 TB 는 clock posedge 직후 blocking 대입으로 입력을 바꿔, DUT 가 같은 edge 에 샘플하는 것과 순서 경쟁이 생겼다.
  iverilog 와 Xcelium 의 `stat` 숫자가 12 cycle 달랐음 → 입력을 반대 edge (negedge) 에서 바꾸도록 수정 → 두 시뮬레이터 바이트 동일.
- **GLS FF 미실시** : min SDF 로 elaboration 하면 xmelab 이 `Building instance specific data structures` 단계에서 끝나지 않는다 (12 시간 이상).
  `-neg_tchk` 제거, `-notimingchecks` 모두 같음. 같은 fast 셀 모델로 SDF 없이 elaborate 하면 5 초. min SDF 는 max 와 구조 (CELL 69,142 · INTERCONNECT 110,278) 가 같고
  PATHPULSE · COND 없음, 음수 값 개수도 칩 v2 min SDF 와 비슷 → 원인 미확인, 툴 쪽 문제로 추정해 기록만 함.
  FF hold 는 P&R STA (FF view, +0.006 ns · 위반 0) 로 대신한다. SS/FF GLS 를 모두 통과한 대표 결과는 칩 v2.

## v2p05 : CTS slew 수정과 sign-off 재실행

**원인.** v2p03 CTS 리포트의 slew 위반 11,279 건은 SDC 의 `set_clock_transition 0.05` (ideal clock 가정값) 를 CCOpt 가 목표 slew 로 가져가서 생겼다.
목표를 명시하고 (`set_ccopt_property target_max_trans 0.1`), 남은 위반 (RAM flop, leaf fanout 100) 은 `max_fanout 32` 로 풀었다. 같은 PlaceOpt DB 에서 CTS 부터 다시 돌렸다.

| 항목 | v2p03 | v2p04 (target 0.1) | v2p05 (+ fanout 32) |
|---|---|---|---|
| slew 위반 | 11,279 | 708 | **0** |
| clock buffer (SYS / UART) | 205 / 9 | 119 / 4 | 354 / 11 |
| CLK_SYS insertion (ns) | 0.842 ~ 0.870 | 0.519 ~ 0.560 | 0.513 ~ 0.555 |
| CLK_SYS skew | 28 ps | 41 ps | 42 ps |
| setup / hold WNS | +1.174 / +0.009 | +1.199 / +0.011 | +1.210 / +0.010 |

**sign-off 재실행 (v2p05, v2p03 과 같은 기준)**

| 단계 | 결과 |
|---|---|
| Tempus (SI on) | setup +1.213 / hold +0.010 ns · CDC +8.229 ns · 위반 0 · check_timing 은 v2p03 과 같음 |
| 출력 부하 민감도 (Tempus) | SDC `set_load 0.01` → 5 / 10 pF 로 바꿔 재분석 : R2O (`o_halt`) +4.183 → +3.947 / +3.647 ns (약 50 ps/pF) · max_transition · max_capacitance 위반 0 |
| hold 기준 | hold WNS +0.010 ns 는 `set_clock_uncertainty -hold 0.05` 를 뺀 값 (실제 여유 약 60 ps) |
| GLS SS / FF (p03_uart) | halt@41501 = RTL · SDFINF 0 · SS 위반 4 = 동기화기 1단 3 + `r_ifidInst_reg[5]` 1 (첫 clock edge 5,503 ps, 리셋 직후 settle · clock 지연이 짧아져 첫 edge 가 앞당겨짐) |
| LEC 합성 ↔ P&R | PO 6 + DFF 10,857 = 10,863 Equivalent |
| PVS DRC | v2p03 과 rule 별 동일 (METAL4 124 + 6 · soft_check 1,000 + 1) → CTS 변경으로 새 위반 0 |
| PVS LVS (flat) | 아래 |
| Voltus static IR | VSS max 2.262 mV / avg 2.015 mV (v2p03 2.394 / 2.106) · 정적 전류 3.547 mA (v2p03 3.707) · threshold 90 mV 의 2.5 %. VSS 최악 2.26 mV 중 Metal9 ring 에서 이미 2.13 mV → drop 대부분이 PAD → ring 구간 (stripe 간격 15 ~ 120 µm 에도 2.27 ~ 2.79 mV 로 둔감한 이유) |

**LEC golden 수정.** 처음 v2p05 LEC 에서 non-equivalent 354 점이 나왔다. golden 으로 `netlist_chip_10ns` 를 썼는데 이 폴더는 데모 펌웨어 ROM (d01_demo) 으로 다시 합성된 것이었다.
P&R 이 실제로 읽은 `netlist_chip_10ns_v2p03` (p03_uart ROM) 으로 바꾸자 0 이 됐다. 같은 golden 으로 v2p03 도 다시 돌려 10,863 EQ 를 확인했다.

**LVS.** UART V3 와 같은 PVS rule, PAD 셀은 `lvs_black_box`, GDS 는 Virtuoso merge (`mcu_chip_top`), source 는 `saveNetlist -includePowerGround -includePhysicalInst -flat` 에서 FILL 인스턴스와 셀 stub module 을 뺀 netlist.

| | v2p03 (layout : schematic) | v2p05 | unmatched |
|---|---|---|---|
| PMOS G45P1SVT | 113,699 : 113,637 | 114,048 : 113,986 | 62 : 0 |
| NMOS G45N1SVT | 101,912 : 101,826 | 102,261 : 102,175 | 86 : 0 |
| IO 소자 P2 · N2SVT | 67 · 67 : 0 | 67 · 67 : 0 | 134 : 0 |
| PAD instance | — : 129 | — : 129 | 0 : 129 |
| net | 124,328 : 124,418 | 124,677 : 124,767 | 2 : 1 |

layout 쪽 unmatched 282 개는 flatten 으로 풀린 PAD 내부 소자, schematic 쪽 129 개는 PAD instance 수와 같다. 불일치 instance 목록은 PAD 계열뿐이고 report 에 `u_mcu` 는 0 회.
core 소자 증가 (+349 / +349) 는 CTS buffer 증가분이다. 판정은 MISMATCH 이고 남은 원인은 IO 라이브러리 (PAD 핀 label · IO bulk), UART V3 와 같다.

## v2p06 : hold ECO 와 flat OCV derate

**결과.** derate ±5 % 에서 hold −0.004 → 0.000 ns (위반 4 → 0), setup +0.771 ns 그대로. 추가한 것은 `CLKBUFX2` 4 개뿐이다. ±10 % 에서는 hold −0.007 ns 가 남는다.

v2p05 의 hold +0.010 ns 는 derate 를 걸지 않은 값이다 (`set_clock_uncertainty -hold 0.05` 는 slack 에 이미 들어 있음).
flat OCV (`set_timing_derate -early X -late Y`, `onChipVariation` · CPPR both) 를 걸고 Tempus 로 sign-off view (setup `FUNC_SS_WORST` · hold `FUNC_FF_BEST`, SI on) 를 다시 봤다. DB 는 읽기만 한다 ([`sta_derate_mcu.tcl`](proj2_make/TOP/APR/scripts_chip/sta_derate_mcu.tcl)).

| derate (early / late) | setup WNS | hold WNS v2p05 | hold WNS v2p06 |
|---|---|---|---|
| 없음 | +1.213 | +0.010 | +0.012 |
| 0.97 / 1.03 | +0.941 | −0.001 | 0.000 |
| 0.95 / 1.05 | +0.773 | −0.004 | +0.001 |
| 0.90 / 1.10 | +0.333 | −0.011 | −0.007 |

setup 은 v2p05 와 v2p06 이 소수 셋째 자리까지 같다. v2p05 열은 같은 derate loop 를 `work_chip_v2p05` 의 DB 에 건 결과이다.

**위반 경로 (v2p05, derate ±5 %).** hold WNS −0.004 · TNS −0.007 ns, 위반 4 경로. 전부 CLK_SYS 안의 flop → flop 직결 (사이에 논리 없음) 이고 동기화기 chain 뒤쪽이다 ([`sta_hold4_mcu.tcl`](proj2_make/TOP/APR/scripts_chip/sta_hold4_mcu.tcl)).

| 모듈 | 시작점 → 끝점 | slack (ns) |
|---|---|---|
| u_gpio | `r_sync2_reg[1]/Q` → `r_prev_reg[1]/D` | −0.004 |
| u_evOverflow | `r_reqSync3_reg/Q` → `o_pulse_reg/SE` | −0.001 |
| u_evParity | `r_reqSync3_reg/Q` → `o_pulse_reg/SE` | −0.001 |
| u_evFrame | `r_reqSync3_reg/Q` → `o_pulse_reg/SE` | −0.000 |

**ECO.** v2p05 의 `ChipFinish.dat` 을 복원하고 derate 0.95 / 1.05 를 건 채 `setOptMode -holdTargetSlack 0` → `optDesign -postRoute -hold` 를 한 번 돌렸다 ([`run_v2p06_eco.tcl`](proj2_make/TOP/APR/scripts_chip/run_v2p06_eco.tcl)). 추가된 것은 `CLKBUFX2` 4 개 (31,587 → 31,591 instance, 제거 0). 이름이 위 경로의 net 과 대응한다 : `FE_PHC6687_r_sync2_1`, `FE_PHC6688 · 6689 · 6690_r_reqSync3`.

| derate ±5 % (Innovus) | v2p05 | v2p06 |
|---|---|---|
| hold WNS | −0.004 (TNS −0.009 · 위반 4) | 0.000 (위반 0) |
| setup WNS | +0.771 | +0.771 |

- 같은 run 의 확인 : `verify_drc` 0 · `verifyConnectivity` 12 (v2p05 와 같음) · max_transition 1 net (−0.004 ns) 은 v2p05 에도 있던 것이고 Tempus 에서는 0 이다.
- Innovus 와 Tempus 는 같은 DB 에서 slack 이 1 ~ 2 ps 다르다 : ±5 % hold 0.000 / +0.001 · setup +0.771 / +0.773, derate 없음 hold +0.014 / +0.012.
- ECO 전 Innovus 수치는 첫 시도 (`holdTargetSlack 0.005`, 채택하지 않음) 의 `timeDesign` 이다. DB 와 derate 는 같다.

**GLS (v2p06 netlist · SDF, p03_uart).** SS (max SDF) PASS 2 / FAIL 0 · FF (min SDF) PASS 2 / FAIL 0 · halt@41501 = RTL · SDFINF 0.
SS 타이밍 위반 4 (동기화기 1단 3 + `r_ifidInst_reg[5]`) 는 v2p05 와 같은 목록이고 FF 는 0 이다.

> [!NOTE]
> **하지 않은 것.** v2p06 LEC (v2p05 는 10,863 Equivalent) · PVS DRC / LVS · GDS merge 는 다시 돌리지 않았다. 바뀐 것은 buffer 4 개뿐이지만 위 세 가지를 다시 확인하지는 않았다.
> hold 목표를 0 으로 잡았으므로 ±5 % 에서도 여유는 0 ps 에 가깝고, ±10 % 에서는 hold −0.007 ns 가 남는다.

## FPGA (CORE-5300)

ASIC sign-off 한 RTL 을 바꾸지 않고 보드 wrapper 만 붙여 Zynq PL 에 올렸다. PS 는 UART 중계만 한다. 자세한 내용 · 막혔던 곳은 [`FPGA/README.md`](proj2_make/TOP/FPGA/README.md).

<img src="proj2_make/TOP/FPGA/docs/board_led5.jpg" width="560"> <img src="proj2_make/TOP/FPGA/docs/scope_tx_U.jpg" width="400">

| 항목 | 결과 |
|---|---|
| 구현 (Vivado 2022.2, clk_sys 50 MHz) | WNS +6.528 / WHS +0.013 ns · LUT 21 % · FF 7 % |
| ASIC 대비 | 같은 RAM 1 KB 가 ASIC 은 DFF 8,192, FPGA 는 LUT RAM 128 로 추론 → FF 10,857 → 2,414 |
| 펌웨어 | `d02_fpga` = `d01_demo` 에서 BAUDDIV 25 (115,412 baud) · TICK 20 ms 만 변경 |
| 보드 | Tera Term 에서 help · led · sw · stat · exit 응답, LED · 스위치 값 일치 |
| 스코프 | TX 'U' (0x55) 5 bit = 43.3 µs → 8.66 µs/bit (설계 8.664 µs) |
| 교차 확인 | `stat` : mcycle / 50 MHz = 18.41 s · timer tick × 20 ms = 18.40 s · 버튼 IRQ 수 = 누른 횟수 |
| 인터럽트 지연 (12-11) | GPIO 핀 ↑ → trap 핸들러 첫 store : scope **336 ns** (시뮬레이션 340 ns = 17 cycles) · `lat` 256 회 24 / 24 cycles |
| 버스 오류 (12-11) | ILA : CFG_BUSY 중 CTRL 쓰기 → PSLVERR · dErr · trap 같은 cycle, 9 cycles 뒤 핸들러 store · `err traps=1 mtval=4000000c OK` |
| UART 허용 오차 (12-11) | PS 쪽 baud 110,000 ~ 121,000 OK (−4.7 % ~ +4.8 %) · 109 k / 122 k FAIL |
