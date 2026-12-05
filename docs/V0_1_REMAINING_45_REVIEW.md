# Etyra v0.1 完整词库扩充审校包（剩余 45 词根 + 373 开放许可关联词）

> 状态：**已人工签核（`approved`）**（签核人：`LovMus`；签核时间：`2026-12-05T10:55:17Z`；15 个剑桥词典定位词保持 `deferred_non_open_locator`）。
> 合并 Pilot Batch 1（5 词根 + 73 词）后，形成完整的 **v0.1 正式词库包：50 个拉丁词根 + 446 个开放许可关联单词**。
> 逐词核对表见 `docs/V0_1_REMAINING_45_WORDS.csv`；已通过 `tools/content/export_core_batch2_seed_v1.py` 导出至 `assets/seed/etyra_v0_1_core_batch2.json`。

---

## 1. 来源复用说明

本批 45 个词根与 373 个待审关联词**全部复用 Pilot Batch 1 中已由 `LovMus` 签核的 5 条开放许可规范来源**（`SRC-WIKTIONARY`、`SRC-WIKTIONARY-TRANS`、`SRC-KAIKKI-WIKT`、`SRC-OEWN-2024`、`SRC-OEWN-2025`），无新增受限或未知来源。

---

## 2. 45 个待签核拉丁词根清单（全部 `pending_review`）

| # | `id` | `lemma` | `displayForm` | `language` | `meaning` | 待审关联词数 | 状态 |
| ---: | --- | --- | --- | --- | --- | ---: | --- |
| 1 | `RC-040` | `vid` | `vid- / vis-` | `Latin` | 看（拉丁 *vidēre*） | 8 | `pending_review` |
| 2 | `RC-001` | `act` | `act- / ag-` | `Latin` | 做；行动（拉丁 *agere*） | 8 | `pending_review` |
| 3 | `RC-011` | `fer` | `fer-` | `Latin` | 携带；带来（拉丁 *ferre*） | 10 | `pending_review` |
| 4 | `RC-019` | `man` | `man- / manu-` | `Latin` | 手（拉丁 *manus*） | 12 | `pending_review` |
| 5 | `RC-033` | `spect` | `spect- / spic-` | `Latin` | 看（拉丁 *specere*） | 9 | `pending_review` |
| 6 | `RC-056` | `pon` | `pon- / pos-` | `Latin` | 放置；放（拉丁 *pōnere*） | 12 | `pending_review` |
| 7 | `RC-073` | `sist` | `sist-` | `Latin` | 站立；使站立（拉丁 *sistere*） | 14 | `pending_review` |
| 8 | `RC-021` | `mot` | `mot- / mov-` | `Latin` | 移动（拉丁 *movēre*） | 11 | `pending_review` |
| 9 | `RC-054` | `tend` | `tend- / tens-` | `Latin` | 伸展；指向（拉丁 *tendere*） | 9 | `pending_review` |
| 10 | `RC-055` | `vert` | `vert- / vers-` | `Latin` | 转动；转向（拉丁 *vertere*） | 10 | `pending_review` |
| 11 | `RC-083` | `plic` | `plic- / ply-` | `Latin` | 折叠（拉丁 *plicāre*） | 12 | `pending_review` |
| 12 | `RC-101` | `part` | `part-` | `Latin` | 部分（拉丁 *pars / partis*） | 12 | `pending_review` |
| 13 | `RC-008` | `dic` | `dic- / dict-` | `Latin` | 说；言（拉丁 *dīcere*） | 8 | `pending_review` |
| 14 | `RC-051` | `pend` | `pend- / pens-` | `Latin` | 悬挂；称量（拉丁 *pendere*） | 11 | `pending_review` |
| 15 | `RC-057` | `gen` | `gen-` | `Latin` | 产生；种类（拉丁 *genus / gignere*） | 3 | `pending_review` |
| 16 | `RC-066` | `reg` | `reg- / rect-` | `Latin` | 规则；管辖（拉丁 *regere*） | 10 | `pending_review` |
| 17 | `RC-005` | `cap` | `cap- / cept- / cip-` | `Latin` | 拿；取；抓（拉丁 *capere*） | 7 | `pending_review` |
| 18 | `RC-012` | `fin` | `fin-` | `Latin` | 终点；界限（拉丁 *fīnis*） | 10 | `pending_review` |
| 19 | `RC-016` | `ject` | `ject-` | `Latin` | 投掷（拉丁 *iacere*） | 10 | `pending_review` |
| 20 | `RC-032` | `script` | `scrib- / script-` | `Latin` | 写（拉丁 *scrībere*） | 4 | `pending_review` |
| 21 | `RC-058` | `grad` | `grad- / gress-` | `Latin` | 步；级（拉丁 *gradus / gradī*） | 5 | `pending_review` |
| 22 | `RC-062` | `sign` | `sign-` | `Latin` | 标记；符号（拉丁 *signum*） | 11 | `pending_review` |
| 23 | `RC-064` | `sens` | `sens- / sent-` | `Latin` | 感觉；感知（拉丁 *sentīre*） | 8 | `pending_review` |
| 24 | `RC-118` | `equ` | `equ-` | `Latin` | 相等（拉丁 *aequus*） | 9 | `pending_review` |
| 25 | `RC-020` | `mit` | `mit- / miss-` | `Latin` | 送；放（拉丁 *mittere*） | 6 | `pending_review` |
| 26 | `RC-027` | `port` | `port-` | `Latin` | 搬运；携带（拉丁 *portāre*，不含港口义） | 4 | `pending_review` |
| 27 | `RC-034` | `struct` | `struct-` | `Latin` | 建造；结构（拉丁 *struere*） | 4 | `pending_review` |
| 28 | `RC-052` | `press` | `press-` | `Latin` | 按压；压（拉丁 *premere*） | 5 | `pending_review` |
| 29 | `RC-084` | `serv` | `serv-` | `Latin` | 守护；服侍（拉丁 *servāre / servīre*） | 10 | `pending_review` |
| 30 | `RC-098` | `mod` | `mod-` | `Latin` | 度量；方式（拉丁 *modus*） | 10 | `pending_review` |
| 31 | `RC-109` | `nat` | `nat-` | `Latin` | 出生（拉丁 *nāscī / nātus*） | 9 | `pending_review` |
| 32 | `RC-111` | `sed` | `sed- / sid- / sess-` | `Latin` | 坐（拉丁 *sedēre*） | 8 | `pending_review` |
| 33 | `RC-116` | `pass` | `pass-` | `Latin` | 步；通过（拉丁 *passus*） | 8 | `pending_review` |
| 34 | `RC-127` | `jur` | `jur- / jud- / just-` | `Latin` | 法律；审判（拉丁 *iūs / iūris*） | 9 | `pending_review` |
| 35 | `RC-009` | `duc` | `duc- / duct-` | `Latin` | 引导；拉（拉丁 *dūcere*） | 7 | `pending_review` |
| 36 | `RC-037` | `ten` | `ten- / tain- / tin-` | `Latin` | 持有；保持（拉丁 *tenēre*） | 7 | `pending_review` |
| 37 | `RC-039` | `tract` | `tract-` | `Latin` | 拉；拖（拉丁 *trahere*） | 6 | `pending_review` |
| 38 | `RC-053` | `solv` | `solv- / solut-` | `Latin` | 松开；解决（拉丁 *solvere*） | 6 | `pending_review` |
| 39 | `RC-072` | `sequ` | `sequ- / secut-` | `Latin` | 跟随（拉丁 *sequī*） | 9 | `pending_review` |
| 40 | `RC-082` | `pet` | `pet-` | `Latin` | 寻求（拉丁 *petere*） | 7 | `pending_review` |
| 41 | `RC-088` | `val` | `val-` | `Latin` | 强壮；有价值（拉丁 *valēre*） | 7 | `pending_review` |
| 42 | `RC-099` | `not` | `not-` | `Latin` | 知道；标记（拉丁 *nōtus / nōscere*） | 8 | `pending_review` |
| 43 | `RC-106` | `uni` | `uni-` | `Latin` | 一（拉丁 *ūnus*） | 8 | `pending_review` |
| 44 | `RC-114` | `quest` | `quest- / quir-` | `Latin` | 询问；寻求（拉丁 *quaerere*） | 8 | `pending_review` |
| 45 | `RC-117` | `lev` | `lev-` | `Latin` | 举起；轻（拉丁 *levāre / levis*） | 6 | `pending_review` |

---

## 3. 自动质量筛查结果

- **精确英文义项对齐**：372 个词通过精确 OEWN 义项 ID 自动对齐；7 个易错回退词（`promote`、`definition`、`suffer`、`differ`、`offer`、`remote`、`motive`）已逐条核对并锁定到准确的高中常见 OEWN 义项。
- **自动剔除受限链接**：15 个构词定位指向 `dictionary.cambridge.org` 的词（`capability`、`educate`、`admission`、`transmit`、`removal`、`importance`、`specify`、`retain`、`provider`、`extension`、`conversion`、`composition`、`generic`、`gentle`、`sentiment`）已自动标记为 `deferred_non_open_locator`，不进入本批导出。
