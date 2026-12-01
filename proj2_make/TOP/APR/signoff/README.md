# Sign-off : MCU chip v2 (`mcu_chip_top`, `work_chip_v2p03`)

P&R DB는 읽기만 하고 저장하지 않았다. Timing은 Tempus, IR drop은 Voltus.

## 1. Sign-off STA (Tempus)

[`sta_tempus_chip.tcl`](sta_tempus_chip.tcl) : UART V3 sign-off STA와 같은 흐름.

1. BEST SPEF 추가 생성. 칩 flow는 WORST만 써서 hold view에 RC가 없다.
2. `read_design` → `read_spef` WORST · BEST
3. `set_propagated_clock` → `update_timing -full`
4. 점검 3종 : check_timing · 주석률 · coverage
5. setup / hold · 도메인별 · CDC 리포트

| 항목 | Innovus (`timeDesign`) | Tempus (SI on) |
|---|---|---|
| Setup WNS (FUNC_SS_WORST) | +1.174 ns | **+1.166 ns** |
| Hold WNS (FUNC_FF_BEST) | +0.009 ns | **+0.009 ns** |
| CLK_SYS setup / hold | — | +1.166 / +0.009 ns |
| CLK_UART setup / hold | — | +17.888 / +0.017 ns |
| CDC SYS → UART (`set_max_delay` 10 ns) | — | +8.412 ns : TX FIFO `r_mem` → `r_txData` |
| CDC UART → SYS | — | +8.170 ns : RX FIFO `r_mem` → `r_prdata` |
| Violated (setup · hold · recovery · removal · pulse width · external delay) | — | **0** |
| SPEF 주석 (real net) | — | 99.96 % (31,564 / 31,578) |

CDC worst는 두 방향 모두 async FIFO 메모리 데이터 경로다.

- 이 경로에는 동기화기가 없다. 읽는 쪽은 쓰기 포인터(Gray)가 2-FF를 거쳐 넘어온 뒤에만 그 칸을 읽는다.
- 그래서 데이터는 최소 2 cycle 전부터 안정돼 있어야 한다.
- `set_max_delay`는 데이터 지연이 그 전제를 넘지 않도록 묶는 제약이다.
- 실제 지연은 약 1.6 ~ 1.8 ns다.

**Untested 분류.** 아래 항목이 전부이며, 모두 SDC 의도와 일치한다.

| Check | 개수 | 이유 |
|---|---|---|
| PulseWidth | 2,377 | reset 핀 RN 2,291 + SN 86, `No endpoint clock`. GLS REMOVAL 경고 수와 같다 |
| Setup · Hold false path | 4 · 57 | GPIO 입력 동기화기 1단(`set_false_path -from i_gpioIn`) + CDC hold(`set_false_path -hold` CLK_SYS ↔ CLK_UART) |
| Setup · Hold const | 3 · 3 | reset synchronizer 1단 D = 1 (sys, UART P/U 리셋) |
| Recovery · Removal false path | 6 · 6 | reset synchronizer 3개 × 2단 RN : 비동기 assert(`set_false_path -from i_rst_n`). 나머지 2,371개 flop은 동기화된 리셋으로 검사됨 |

## 2. Static IR drop (Voltus) : Metal8 stripe pitch

| 순서 | 스크립트 | 내용 |
|---|---|---|
| 1 | [`ir/ir_make.tcl`](ir/ir_make.tcl) | v2p03 DB에서 Metal8 stripe만 지우고 15 / 60 / 120 µm로 다시 깔아 netlist · DEF · SPEF 출력. 배치 · 신호 배선은 그대로라 변수는 stripe 간격 하나 |
| 2 | [`ir/pad_swire_probe.tcl`](ir/pad_swire_probe.tcl) | core 전원 PAD → core ring Metal3 iowire 좌표 조회 (전압원 위치) |
| 3 | [`ir/voltus_ir.tcl`](ir/voltus_ir.tcl) | static power (vectorless, input activity 0.2) → tech-only PGV → rail analysis |

- **라이선스** : 작업 서버는 Innovus 기본 라이선스라 `analyze_rail`이 막힌다(`IMPLIC-90`, `VOLTUS-1059`). 그래서 Voltus XL이 있는 수업 서버로 압축한 입력(51 MB)을 옮겨 실행하고, 끝난 뒤 삭제했다.
- **전압원** : `create_power_pads -auto_fetch`는 VDD 전압원을 모든 PAD의 IO-ring 레일에 180개 넘게 잡아 낙관적이었고, VSS는 실패했다. 그래서 실제 core 전원 PAD 4개(PVDD_L/R, PVSS_L/R)의 iowire PAD 쪽 끝 좌표로 고정했다.
- **연결 확인** : `pg_conn.rpt`의 open은 pitch를 바꿔도 위쪽 corner 핀과 PAD 행 레일 조각뿐이다(칩 P&R connectivity info와 같은 위치). 새로 끊긴 곳은 없다.

| Stripe pitch | VSS bounce max | VSS 평균 | VDD 최저 | 위반 (threshold 10 %) |
|---|---|---|---|---|
| 15 µm | 2.265 mV | 2.034 mV | 0.898 V | 0 |
| **30 µm (as built)** | 2.394 mV | 2.106 mV | 0.898 V | 0 |
| 60 µm | 2.553 mV | 2.137 mV | 0.897 V | 0 |
| 120 µm | 2.789 mV | 2.237 mV | 0.897 V | 0 |

공통 조건 : 총 전류 3.707 mA, 전압원은 net당 PAD 2개. VDD 리포트는 V 셋째 자리까지만 나와 pitch 비교는 VSS 값으로 했다.

![VSS IR map by stripe pitch](ir/ir_vss_pitch.png)

**판단**

- **IR 크기.** 코어 전류가 3.7 mA라 static IR은 2.3 ~ 2.8 mV다. threshold 90 mV의 약 3%다.
- **stripe 간격의 영향.** 15 → 120 µm(8배 성김)에서 worst가 +23% 늘었다. 촘촘하면 넓고 평평한 분포가 되고, 성기면 stripe 사이에 핫스팟이 생긴다.
- **drop이 생기는 곳.** 전압원에 가장 가까운 코어 좌우 끝도 이미 약 0.85 ~ 1.1 mV다. 전체 drop의 약 40%가 PAD → iowire → core ring 경로에서 생긴다. 이 설계에서는 stripe 간격보다 전원 PAD 수와 위치가 IR을 정한다.
- **결론.** 120 µm로 넓혀도 여유가 충분해 Metal8 배선과 via를 아낄 수 있다.
- **한계.** vectorless static 분석이다. dynamic IR(동시 스위칭)과 EM은 보지 않았다. 핫스팟이 아래쪽으로 치우친 원인(셀 밀도로 추정)은 확인하지 않았다.

PDK 경로와 라이브러리 파일은 저장소에 넣지 않는다. `ir/ir_pdk_local.tcl`이 `LEFS`와 `TCH`를 정의하며, 이 파일은 커밋하지 않는다.
