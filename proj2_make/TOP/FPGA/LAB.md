# FPGA LAB : CORE-5300 보드 실험 (2026-12-11)

같은 ASIC RTL(`RTL/MCU_V1`)은 그대로 두고, 보드 wrapper에 `LAB` parameter만 추가했다 (`LAB=0`이면 기존과 동일, `sim/tb_fpga_core.v` 다시 PASS).
펌웨어 `d03_lab`, PS 프로그램 `sw/relay_lab.c`, 빌드 스크립트 `scripts/build_lab.tcl` 로 아래 실험을 했다.

<img src="docs/lab_setup.jpg" width="640">

## 결과 요약

| # | 실험 | 시뮬레이션 기대 | 보드 실측 | 판정 |
|---|---|---|---|---|
| ① | 인터럽트 지연 (scope, CH1 상승 → 하강) | 340 ns = 17 cycles | **336 ns** (커서, 200 ns/div) | 일치 (커서 오차 범위) |
| ① | `lat` (mcycle, 256회) | min = max = 24 cycles | **min 24 · max 24 · avg 24.00** | 일치, 흔들림 0 |
| ① | `pulse` 연속 | — | 7,912,855 회 · 16,692,881 회 멈춤 없음 | 동작 |
| ② | 버스 오류 ILA (trigger `apbErr == 1`) | PSLVERR → dErr → trap | 같은 cycle 에 `apbErr` · `dErr` · CSR trap 입력 = 1, **9 cycles 뒤** 핸들러 첫 store (GPIO_OUT) 가 APB 에 | 일치 |
| ② | `err` | traps=1 · mtval=4000000c | **`err traps=1 mtval=4000000c OK`** (2회) | 일치 |
| ④ | UART 허용 오차 (`~sweep`, 200 byte 왕복) | ≈ ±4.5 % | **110,000 ~ 121,000 OK** (−4.7 % ~ +4.8 %), 109,000 · 122,000 FAIL | 이론 범위와 일치 |
| ③ | CDC 장시간 (`lab_s50_ps`) | bad 0 · lost 0 | 미실시 | — |
| ⑤ | FPGA fmax | — | 빌드 timing 만 : 75 MHz WNS +1.015 · 100 MHz WNS +0.350 ns (보드 미실시) | 빌드만 |

## LAB wrapper (`src/mcu_fpga_core.v`, `LAB=1`)

```
GPIO_OUT[1] ──┬── M17 (je_rx)  → scope CH1   stimulus
              └── OR PB1 → GPIO_IN[3] → GPIO 2-FF sync → rising-edge IRQ → core trap
GPIO_OUT[0] ───── M18 (je_halt)→ scope CH2   handler mark (lab_entry 의 첫 store)
G15 (je_tx) = MCU UART TX (기존과 같음)
```

CAMERA 헤더 (P2, Select SW = CAMERA) 위치 : 카메라 모듈 뒷면 라벨 순서 그대로, 모터 쪽이 1행.
`1행 PWDN (M18) | RST (M17)` · `6행 MCLK (G15 = UART TX)` · `9행 GND | 3.3V` — 보드에서 신호로 확인 (RST 펄스, MCLK = UART, 9행 오른쪽 3.3 V).

## ① 인터럽트 지연

`lab_entry` 의 첫 store 가 `GPIO_OUT = 0b01` 이라 **stimulus 비트(M17)가 내려가는 순간 = mark(M18)가 올라가는 순간**이다.
그래서 CH1 펄스 폭 하나가 "GPIO 핀 상승 → trap 핸들러 첫 store" 시간이다.

| scope (R&S RTB2002, trigger CH1 ↑ 1.6 V, 200 ns/div) | Tera Term |
|---|---|
| ![scope](docs/lab_scope_irq.jpg) | ![lat](docs/lab_teraterm.png) |

- t1 (CH1 하강) = 336 ns, trigger (CH1 상승) = 0 s → **Δt 336 ns** (≈ 16.8 × 20 ns). 시뮬레이션 `tb_lab` 은 256 회 모두 340 ns.
- `lat` 24 cycles 은 stimulus 직전 `csrr mcycle` ~ mark 직후 `csrr mcycle` 이라 핀 대 핀 17 cycles 보다 명령 몇 개만큼 길다.
- CH2 (M18) 는 이번 사진에서 프로브 접촉이 불안정해 에지 결합 잡음만 보인다 → 측정은 CH1 펄스 폭 기준.

## ② 버스 오류 ILA (`lab_s50_mmcm_ila`)

`err` : UART CTRL 을 연속 2번 쓴다 → 2번째는 CFG_BUSY 중이라 PSLVERR → store access fault (mcause 7, mtval 0x4000000C).
1 sample = clk_sys 1 cycle = 20 ns, trigger position 1024.

![ila apb](docs/lab_ila_apb.png)

| sample | psel | paddr | pwrite | 의미 |
|---|---|---|---|---|
| 1010 ~ 1013 | UART | 0x08 | 0 | STATUS 읽기 (CFG_BUSY 대기) |
| 1020 ~ 1022 | UART | 0x0C | 1 | CTRL 1번째 쓰기 → 수락, CFG_BUSY 시작 |
| 1023 ~ 1024 | UART | 0x0C | 1 | CTRL 2번째 쓰기 → **1024 `apbErr` = 1** (access 단계 PSLVERR) |
| 1033 ~ 1035 | GPIO | 0x04 | 1 | trap 핸들러 첫 store (`lab_entry` GPIO_OUT) |

![ila trap](docs/lab_ila_trap.png)

- sample 1024 에서 `apbErr` · `dErr` · CSR trap 입력 핀 (`u_csr_i_*` : i_trap · cause · tval 비트로 들어가는 넷, 합성 후 이름) 이 함께 1.
- probe 는 `build_lab.tcl` 이 넷 이름(psel · penable · pwrite · paddr · apbErr · dErr · irq) 과 CSR 입력 핀(i_trap · i_trapCause · i_trapTval) 으로 찾는다.
  CSR 쪽은 합성 후 넷 이름만 남아서 개별 비트가 어느 필드인지는 이름만으로 구분하지 않았다.

## ④ UART 허용 오차

![sweep](docs/lab_sweep.png)

- MCU 쪽 baud 115,412 (48.01 MHz / 416). PS 쪽만 1,000 간격으로 바꾸며 200 byte echo.
- OK 110,000 ~ 121,000 = −4.7 % ~ +4.8 %. 16배 오버샘플링 · bit 중앙 샘플 · 10 bit 프레임이면 이론 한계 ≈ (0.5 − 1/16) / 9.5 ≈ 4.6 %.
- 경계는 1,000 단위 해상도이고, PS UART 실제 baud 도 분주비 때문에 표기값과 조금 다르다.

## 빌드 (Vivado 2022.2, PC `C:\fpga`)

| tag | 용도 | WNS / WHS (ns) |
|---|---|---|
| `lab_s50_mmcm_ila` | ① ② ④ (ILA 14 probes) | +6.021 / +0.031 |
| `lab_s50_ps` | ③ (clk_uart = PS FCLK1) | +5.325 / +0.044 |
| `lab_s75_mmcm` | ⑤ | +1.015 / +0.012 |
| `lab_s100_mmcm` | ⑤ | +0.350 / +0.015 |

- 100 MHz critical path : `r_exmemAddr_reg` → load 데이터 레지스터 CE, 9 levels, fanout 141, net 6.815 / logic 2.354 ns (net 지배).
- ILA 빌드 자원 : LUT 5,399 (30.7 %) · FF 5,031 (기본 3,747 / 2,414).
- `lab_s50_ps` report_cdc : clk_sys → clk_uart 46 endpoints safe · unsafe 0, "No ASYNC_REG" 14 / 19 (ASYNC_REG 속성은 아직 미적용).

```
run_lab_builds.bat  : 4 개 빌드 차례로  → out_lab/<tag>.xsa .bit (.ltx)
run_lab_ila.bat     : lab_s50_mmcm_ila 만 다시
vivado -mode batch -source scripts/build_lab.tcl -tclargs ila | ps | mmcm | <MHz>
```

Vitis : XSA 마다 platform → Empty C app → `sw/relay_lab.c` → Build. Run Configuration 의 **Initialization File = 그 platform 의 ps7_init.tcl**.

## 막혔던 곳 (2026-12-11)

| 증상 | 원인 → 조치 |
|---|---|
| 보드 USB 를 꽂으면 PC 키보드까지 끊김 · COM4 가 Tera Term 에 안 잡힘 | scope 접지 클립이 마이크로 USB 플러그를 물고 당김 → 접지를 USB/OTG 쉘로 옮김 |
| CH1 이 3 V 일직선 | 헤더 방향 추정이 위아래 반대 → 핀을 하나씩 찍어 확인 (펄스 = RST, UART 파형 = MCLK, 3.3 V = 9행 오른쪽) |
| ILA probe 이름이 `u_csr_i_*_n_0` | CSR 입력 핀으로 찾은 넷의 합성 후 이름 (정상) · trigger 조건 없이 Run 하면 즉시 캡처 → `apbErr == 1` 지정 |

## 시뮬레이션 (`sim/tb_lab.v`, Icarus, 결과 `sim/tb_lab_result.txt`)

```
cd sim
iverilog -g2012 -f files_lab.f -o tb_lab && vvp tb_lab     # lat : pin-to-pin 340 ns (17 cycles) x 256
vvp tb_lab +NOLAT                                          # err · echo · stat
```
