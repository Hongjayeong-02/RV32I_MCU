# FPGA : 같은 RTL을 CORE-5300 (XC7Z010-1CLG400C)에

ASIC sign-off에 쓴 `RTL/MCU_V1`을 **수정 없이** PL에 올리고, 보드 wrapper (`src/mcu_fpga_core.v`)만 추가했다.
PS(Cortex-A9)는 UART 중계만 한다.

```
PC Tera Term ⇄ JTAG/SERIAL USB ⇄ PS UART0 (MIO 14/15) ⇄ sw/relay.c ⇄ PS UART1 (EMIO) ⇄ PL : mcu_top (RV32I + UART V4)
PL clk 50 MHz (U18) → clk_wiz → clk_sys 50 MHz / clk_uart 48.01 MHz
SW[2:0] + PL PB1 → GPIO_IN · GPIO_OUT → PL LED[3:0] · PL PB0 = MCU reset
CAMERA 헤더 (Select SW = CAMERA) : G15 = uartTx (스코프)
```

| 파일 | 내용 |
|---|---|
| `src/mcu_fpga_core.v` | 보드 wrapper (Block Design module reference) |
| `src/mcu_fpga.xdc` | CORE-5300 핀 (보드 핀표) · clk_sys ↔ clk_uart CDC max_delay (ASIC SDC와 같은 규칙) |
| `sw/relay.c` | Vitis standalone · UART0 ⇄ UART1 polling 중계 |
| `scripts/build_fpga.tcl` · `build_vitis.tcl` | GUI 순서를 Tcl로 옮긴 것 (실측은 GUI로 진행 · 스크립트 batch 실행은 미확인) |
| `sim/tb_fpga_core.v` | 보드 속도 시뮬레이션 (50 / 48 MHz, host 115,200) · 결과 `tb_fpga_core_result.txt` |
| `../SIM/PROG/d02_fpga` · `TOOLS/tests/d02_fpga.c` | 펌웨어 : `d01_demo`에서 BAUDDIV 1 → 25, TICK 2,000 → 1,000,000 (20 ms)만 변경 |
| **`LAB.md`** · `src/mcu_fpga_lab.xdc` · `scripts/build_lab.tcl` · `sw/relay_lab.c` · `sim/tb_lab.v` · `../SIM/PROG/d03_lab*` | **보드 실험 (2026-12-11)** : 인터럽트 지연 scope · 버스 오류 ILA · UART 허용 오차 |

## 결과 (2026-12-03)
| 항목 | 값 |
|---|---|
| Vivado 2022.2 timing (clk_sys 50 MHz) | WNS +6.528 ns · WHS +0.013 ns · 실패 0 |
| 자원 | LUT 3,747 (21 %) · FF 2,414 (7 %) · LUT RAM 142 · MMCM 1 |
| ASIC 대비 | RAM 1 KB : DFF 8,192 → LUT RAM 128 · ROM 4 KB : LUT 981 + F7/F8 148 · regfile : FF 992 (같음) |
| 콘솔 | `help` · `led` · `sw` · `stat` · `exit` 모두 응답 · LED · 스위치 값 일치 |
| UART TX 비트 폭 (R&S RTB2002) | 'U' 0x55 5 bit = 43.3 µs → **8.66 µs/bit** (설계 48.01 MHz / 416 = 8.664 µs) |
| 시간 교차 확인 (`stat`) | mcycle / 50 MHz = 18.41 s · timer tick × 20 ms = 18.40 s |
| GPIO IRQ | PL PB1 누른 횟수 = `btn` 값 |

## 보드 실험 (2026-12-11) — 자세한 내용 [`LAB.md`](LAB.md)

| 실험 | 시뮬레이션 | 보드 |
|---|---|---|
| 인터럽트 지연 (GPIO 핀 ↑ → trap 핸들러 첫 store, scope) | 340 ns (17 cycles) | **336 ns** |
| `lat` (mcycle, 256 회) | 24 / 24 | **24 / 24 · avg 24.00** |
| 버스 오류 ILA (CFG_BUSY 중 CTRL 쓰기) | PSLVERR → trap | 같은 cycle `apbErr` · `dErr` · CSR trap 입력, 9 cycles 뒤 핸들러 store · `mtval 4000000c` |
| UART 허용 오차 (`~sweep`) | ≈ ±4.6 % | 110 k ~ 121 k baud OK (−4.7 % ~ +4.8 %) |

<img src="docs/lab_scope_irq.jpg" width="440"> <img src="docs/lab_ila_apb.png" width="520">

## 사진 · 측정 (2026-12-03)

**보드 동작.** 콘솔에서 `led 5` 입력 → PL LED4..LED1 = 0101 (LED3 · LED1 점등). 왼쪽 위는 같은 사진의 LED 부분 확대.

![CORE-5300 led 5](docs/board_led5.jpg)

**콘솔 (Tera Term, 115,200 8N1).** PC ↔ PS UART0 ↔ relay.c ↔ PS UART1 (EMIO) ↔ PL MCU UART. `stat` 은 mcycle · minstret · timer tick · 버튼 IRQ 수.

<img src="docs/teraterm_console.png" width="480">

**UART TX 파형 (R&S RTB2002, 10 µs/div, trigger 하강 1.6 V).** 보드 핀 = MCU `o_uartTx` 를 그대로 낸 `je_tx`.

| 문자 | 파형 | 읽는 법 (LSB 먼저) |
|---|---|---|
| `U` 0x55 | ![U](docs/scope_tx_U.jpg) | start 0 → 1 0 1 0 1 0 1 0 → stop 1 · 커서 t1 → t2 = 5 bit = 43.3 µs → **8.66 µs/bit** (설계 416 / 48.01 MHz = 8.664 µs, 115,412 baud) |
| `\r` 0x0D | ![CR](docs/scope_tx_cr.jpg) | start 0 → 1 0 1 1 0 0 0 0 → stop 1 · 뒤쪽 low 4 bit 구간 ≈ 34.6 µs |

**Vivado (impl, clk_sys 50 MHz).**

![timing](docs/vivado_timing.png)

![utilization](docs/vivado_util.png)

## 막혔던 곳
| 증상 | 원인 → 확인 |
|---|---|
| 처음 프로젝트를 Zybo Z7 기준으로 만듦 | 실제 보드는 CORE-5300 · 핀표로 XDC 다시 작성 (칩은 같은 XC7Z010) |
| Launch 후 Tera Term 무응답 | 보드 매뉴얼 : USB 시리얼 = **UART0 MIO 14/15** → UART0 ↔ UART1 역할 교체 |
| 교체 후에도 무응답 | 실행에 쓰인 `relay/_ide/psinit/ps7_init.tcl` 에 MIO 48/49 설정(`0xF80007C0`)만 있음 = 앱 생성 때 복사된 옛 파일 → XSA 안의 ps7_init.tcl (`0xF8000738` MIO 14) 을 Run Configuration 에 직접 지정 |

## 실행 순서 (Windows)
1. Vivado : `vivado -mode batch -source scripts/build_fpga.tcl` (또는 GUI로 같은 Block Design) → `out/mcu_fpga.xsa`
2. Vitis : platform from XSA → Empty C app → `sw/relay.c` → Build
3. Run Configuration → Target Setup : Program FPGA ✔ · **Initialization File = XSA 안의 ps7_init.tcl**
4. 부트 스위치 JTAG · Tera Term 115200 8N1 · PL PB0 → banner
