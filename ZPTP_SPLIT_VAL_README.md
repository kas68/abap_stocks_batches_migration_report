# ZPTP_SPLIT_VAL_MIG — HBM Split Valuation (program v1.7)

Inter-plant transfer (mvt 301) of **unrestricted** stock from source plant **8P01** to the
new Split-Valuation plant **8Q01**. Both plants are defaults on the selection screen and stay
obligatory and validated against T001W. Handles **both batch-managed and non-batch-managed** materials.
Mapping and quantities come from the HBM Valuation Type Input File.

## Files
This repository holds the code only; version history is kept in git (the former
`*_v0.1_backup` / `*_v0.2_backup` copies are no longer needed).

- `ZPTP_SPLIT_VAL_MIG.abap` — executable report (SE38).
- `ZPTP_SPLIT_VAL_DDIC.txt` — SE11 tables, data elements, and message class ZPTP_SPLIT_VAL (002–023).
- `ZPTP_SPLIT_VAL_README.md` — this file, the technical documentation.
- `ZPTP_SPLIT_VAL_FUNCTIONAL_SPEC.md` — functional specification and user guide (processing,
  selection-screen parameters, input file format, results).
- `ZPTP_SPLIT_VAL_SPEC_FONCTIONNELLE.md` — the same specification and user guide in French.
- `ZPTP_SVAL_FILE_RFC.abap` — function group ZPTP_SVAL_FILE: remote-enabled file access on a chosen
  application server, used by ZPTP_SPLIT_VAL_MIG_UPLOAD (v0.6).
- `ZPTP_SPLIT_VAL_MIG_UTILITY.abap` — report that builds the input file from SAP data (see
  "Utility report" below).
- `HIGH_LEVEL_OVERVIEW.md` — non-technical overview of the program.
- `SAP ABAP Development Standard and Namimg Conventions.docx` — the customer's development
  standards and naming conventions (Sysmex D-Project, v1.2).

## What changed in v1.2 – v1.7

- v1.2: server file F4 replaced by a file list of one directory (`F_F4_SERVER`, `EPS2_GET_DIRECTORY_LISTING`).
- v1.3: file lines cleaned before splitting (`F_CLEAN_LINE`: CR, BOM, zero-width and non-breaking spaces);
  unit converted in the logon language, then English, then as internal unit (T006).
- v1.4: `P_MAXMT` maximum number of materials per run (default 9 999 999), message 056.
- v1.5: `P_JOB` runs the report as a background job started immediately (`F_SUBMIT_JOB`).
- v1.6: SAP stock missing from the file is posted with a warning (message 010, type W) instead of the
  I / X statuses; RUN_ID first ALV column; `P_NOQTY` moved to Run control.
- v1.7: block B6 "Stock scope" (`P_ST1`..`P_ST5`, `F_SCOPE_QTY`) removed: the file is always compared
  with the stock that is moved. Delete text symbol `B06` and the selection texts `P_ST1`..`P_ST5`.

## What changed in v1.1 (detailed log)

- `GTY_OUT-BWART` (new ALV column *Mvt type*): `F_ADD_LOG` writes it to `ZPTP_MOV_EXEC-BWART` (301 when blank).
- `F_POST_CHAIN` returns one `GTY_STEP` per movement (343 / 321, 301, 344 / 322, reversal) with its own
  status, document and message; `F_PROCESS_LINES` logs one row per movement and storage location.
  Statuses: S posted, E failed, W last movement failed, T simulated (movement 1 only).
- `F_LOG_RUN_PARAMS` (called at the end of `F_INIT`): one row per run, message 054, with option, transfer
  mode, stock scope, quantity check on / off, FULL / DIRECT, P_ZBAT, reprocess.
- `F_LOG_LOT_LEFT` (mode 3, from `F_READ_SAP_STOCK`): one row per material / batch / storage location
  whose QI stock is partly held by open inspection lots, message 055, for the materials of the run.
- Messages 054 and 055 to create in SE91. Anything counting `ZPTP_MOV_EXEC` rows per file line must
  filter on `BWART = '301'`.

## What changed in v1.11 (file name check)
- `F_CHECK_FILE_NAME`, called from `F_CHECK_SCREEN` (on execution) and from `F_READ_INPUT` (so that a
  background job is checked too): the file name, without its directory and in upper case, must match
  the stock type transferred: 1 unrestricted → contains `UNRESTRICTED`; 2 blocked → contains `BLOCK`;
  3 QI without lot → contains `QI` and not `QI_LOT`. Otherwise error, nothing is read or posted.
  Applies to options 1 and 2; transfer mode 4 (project stock) reads no file.
- New checkbox `P_NOFNM` *Deactivate file name check* in Run control (blank by default) bypasses it. The
  run header and the run log show whether the check was on.
- The default names produced by ZPTP_SPLIT_VAL_MIG_UTILITY (`..._UNRESTRICTED_...`, `..._BLOCKED_...`,
  `..._QI_...`, `..._QI_LOT_...`) pass the check for their own stock type.

## What changed in v1.12 (forced quantity)
- New checkbox `P_FQTY` *Force qty to source stock* in Run control (blank by default). Option 1,
  transfer modes 1 – 3 (option 2 and mode 4 already move the whole stock and ignore it).
- `F_FORCE_QTY`, called after `F_READ_SAP_STOCK` and the reprocess filter, before
  `F_CHECK_SAP_NOT_IN_FILE`: the quantity of every usable file line is replaced by the stock of its
  material + batch that the transfer mode moves in `P_WSRC` (`GT_STOCK-MFREE`: unrestricted, blocked,
  or QI without inspection lot, all storage locations). Several lines for one material + batch: the
  first line with a quantity in the file (else the first line) carries the stock, the others get 0.
  No stock in the source plant: 0, so the line ends in status Z (and `P_ZBAT` applies).
- The file quantity is kept in `GTY_INPUT_RAW-MFILE` and shown in *File Qty* (`QTY_INPUT`); a line whose
  quantity changes carries a warning (message 060, type W). `GT_INPUT_SUM` is rebuilt, so the
  quantity check 3.5 compares the forced quantities and passes.
- Run header and run log (054) show `quantity: forced to stock of <plant>` or `from file`.
- Message 060 to create in SE91; selection text `P_FQTY`.

## What changed in v1.13 (online mode)
- New radio buttons in Run control: `P_BGD` *Background - all lines* (default) and `P_ONL` *Online - post
  line by line*. Background runs exactly as before (in dialog, or as a job with `P_JOB`).
- Refactoring, no change of behaviour: the loop bodies of `F_PROCESS_LINES` and `F_PROCESS_PROJECT` are
  now `F_PROCESS_LINE` and `F_PROCESS_PRJ_LINE` (one input line each). The batch-extension memo
  (`GT_DONE`) and the mode-4 valuation-type memo (`GT_PRJ_VT`, type `GTY_PRJ_VT`) became global.
  `F_ADD_LOG` copies `GV_CUR_LINE` (index of the line in `GT_INPUT_RAW`) to the new ALV field `LINE_ID`.
- Online: `F_ONLINE_LIST` runs instead of the posting loop, after all the preparation steps (file
  checks, stock, forced quantity, reconciliation, max. materials, already posted). One ALV row per line,
  status **R** (ready, ALV only, not written to ZPTP_MOV_EXEC). Lines that cannot be posted (rejected by
  a file check, zero quantity without `P_ZBAT`) are processed and logged at once. `GT_LINE` keeps the
  state of every line: R ready, F failed (can be posted again), D posted / simulated, N nothing to post.
- ALV: selection box `SEL`, column *Line*, sorted by line; GUI status `ZMIG_ALV` (`F_SET_STATUS`) and
  `F_USER_COMMAND`: function `POST` takes exactly one ticked line, asks for confirmation, removes a
  failed batch extension / valuation type of that batch from the memo, runs `F_PROCESS_LINE` (or
  `F_PROCESS_PRJ_LINE`), saves the log (same RUN_ID and sequence) and replaces the rows of the line with
  the result rows. Done = a T row, or a 301 row in S / W with a document (not 022), or a zero-stock batch
  created; a failed 344 / 322 reversal also closes the line (stock to put back by hand).
- `P_TEST` applies to the online posting (simulation). `P_ONL` with `P_JOB` is refused on the screen,
  and in a background job (`SY-BATCH`).
- To create in SE41: GUI status **ZMIG_ALV** of program ZPTP_SPLIT_VAL_MIG, copied from program SAPLKKBL,
  status STANDARD_FULLSCREEN, with a new application-toolbar function **POST** (text *Post*, icon
  ICON_POSTING, function type blank). Selection texts `P_BGD` and `P_ONL`.

## ZPTP_SPLIT_VAL_MIG_UPLOAD v0.6 (choice of the application server)
- New block B9 *Application server*: `P_ASRV` (MSXXLIST-NAME), the instance whose file system is read or
  written, as named in SM51 (e.g. `hbmapp02_HBM_00`). Default: the current instance (profile parameter
  `rdisp/myname`, `INITIALIZATION`). F4 `F_F4_ASRV` lists the active instances (`TH_SERVER_LIST`); on
  execution `F_CHECK_ASRV` refuses an instance that is not active.
- Every server file access goes through the new remote-enabled function modules of function group
  **ZPTP_SVAL_FILE** (source in `ZPTP_SVAL_FILE_RFC.abap`): `Z_PTP_SVAL_DIR_PATH` (AL11 name → path, per
  instance), `Z_PTP_SVAL_DIR_LIST`, `Z_PTP_SVAL_FILE_EXISTS`, `Z_PTP_SVAL_FILE_READ`, `Z_PTP_SVAL_FILE_WRITE`.
  They are called locally for the current server and with `DESTINATION <instance>` for another one (an
  instance name of the same system is a valid RFC destination, no SM59 entry). Wrappers `F_SRV_*`,
  `F_SET_DEST`, `F_DEST_FROM_SCREEN` (the F4 helps read `P_ASRV` from the screen first). RFC failures are
  reported with the server name.
- File content now in `SOLIX_TAB` (RFC-compatible) instead of a table of X255.
- **To create first:** function group ZPTP_SVAL_FILE with the five modules (remote-enabled, parameters by
  value, interfaces in the source comments), then activate the report. Text symbol `B09` *Application
  server*, selection text `P_ASRV` *Application server*. Authorization: S_RFC for function group
  ZPTP_SVAL_FILE (activity 16), S_DATASET on the target server as before.

## ZPTP_SPLIT_VAL_MIG_UPLOAD v0.5 (download from the server)
- New block B0 *Direction*: `P_UPL` upload PC → server (default, as before) / `P_DNL` download server → PC
  (`USER-COMMAND dir`; `AT SELECTION-SCREEN OUTPUT` opens only the fields of the chosen direction).
- New block B2 *Download*: `P_DFILE` file on the server (full path; F4 `F_F4_SERVER_FILE` lists the files
  of the directory typed: a path, an AL11 directory name, or DIR_HOME), `P_DDIR` folder on the PC (F4
  `F_F4_PC_FOLDER`, SAP GUI folder dialog), `P_DOVR` replace on the PC without asking.
- `F_READ_SERVER`: `OPEN DATASET ... FOR INPUT IN BINARY MODE`, `READ DATASET ... ACTUAL LENGTH` into
  `GT_BIN`. `F_DOWNLOAD`: target = PC folder + name of the server file; confirmation when the file exists
  on the PC (`FILE_EXIST`) unless `P_DOVR`; `GUI_DOWNLOAD` as BIN with `BIN_FILESIZE`, so the content is
  unchanged. Dialog only; S_DATASET read access needed.
- Text symbols `B00` *Direction*, `B02` *Download*; selection texts `P_UPL` *Upload PC -> server*,
  `P_DNL` *Download server -> PC*, `P_DFILE` *File on the server*, `P_DDIR` *Folder on the PC*, `P_DOVR`
  *Replace without asking*.

## ZPTP_SPLIT_VAL_BATCH_COPY v1.9 (valuation type from ZPTP_301_VALTYPE)
- Materials not split-valuated in the target plant: unchanged, the batch is copied without valuation type.
- Split-valuated materials, Material + Batch in the file: the valuation type of the file line is used and
  `ZPTP_301_VALTYPE` is not read for that batch (override). A file line without valuation type is an error,
  as before; several valuation types for the batch too. Batch not in the file: `F_DETERMINE_VALTYPE` reads the active `ZPTP_301_VALTYPE` entries with WERKS = target plant, MTART =
  material type (MARA), GJAHR =
  1. the reference fiscal year: fiscal year of the earliest BUDAT of the batch in the source plant, from
     MATDOC (`RECORD_TYPE = 'MDOC'`, `REVERSAL_MOVEMENT` and `CANCELLED` blank, so reversals and the
     movements they reversed are left out). The material is matched on `MATBF` (material in respect of
     which stock is managed), not `MATNR`: `MATBF` is a field of a MATDOC index (ATC priority 1 "Large
     table: no field of a HDB table index"), and it equals MCHA-MATNR of the batch;
  2. no movement, or no entry for that year: the current fiscal year (run date).

  Several active entries for the year read: error, no fallback. No entry in either year: error naming
  the material, batch, both plants, material type and the fiscal years tried. An entry with BWTAR
  blank is an error too. In every error case the batch is not created and the run goes on.
  No generic entries (blank plant or material type) are used here, unlike transfer mode 4 of
  ZPTP_SPLIT_VAL_MIG. The valuation type must still exist in MBEW of the target plant.
- Fiscal years use the fiscal year variant of the company code of the target plant (T001W-BWKEY ->
  T001K-BUKRS -> T001-PERIV, `DATE_TO_PERIOD_CONVERT`, buffered per date in `GT_FY`), as in
  ZPTP_SPLIT_VAL_MIG.
- `F_READ_VALTYPE_DATA` (after `F_MATCH_FILE`) reads the fiscal year variant, the entries of the target
  plant (`GT_VTRULE`) and the first movements (`GT_FIRST`, one `FOR ALL ENTRIES` select on MATDOC). It
  does so only when a split-valuated batch is not in the file.
- `P_FILE` stays mandatory. A file without item line is accepted: every valuation type then comes from
  `ZPTP_301_VALTYPE`.
- New ALV column *Val.type origin* (`VTSRC`), for example `File line 12 (overrides ZPTP_301_VALTYPE)`,
  `ZPTP_301_VALTYPE 2025, first movement 12.03.2025`, `ZPTP_301_VALTYPE 2026 (current), none for 2025`.
  The messages for a batch already in the target plant with another valuation type now say "expected"
  instead of "file gives".
- The errors are written to the result list (status E, message; spool in a job). The program still
  has no database log.

## ZPTP_SPLIT_VAL_BATCH_COPY v1.8 (list by material)
- ALV sort: `MATNR` ascending with a separator line (`GROUP = 'UL'`) between two materials, then `CHARG`
  ascending; the status grouping (`SORT_KEY`, `STATTX`) is no longer used for the sort (`STATTX` stays as
  a column). `F_ALV_BANDS` sorts `GT_OUT` the same way, so the material bands follow the list.
- Column *In file* moved after *Batch*.

## ZPTP_SPLIT_VAL_BATCH_COPY v1.7 (posting result in strong colours)
- New field `GTY_OUT-POSTED`, set when `F_COPY_BATCH` runs for the row (Post button online, or the
  background run). `F_SET_COLOR` then colours the whole row strong green `C511` when the batch was created
  (S) and strong red `C611` when the creation failed (E), the codes of ZPTP_SPLIT_VAL_MIG. Rows not posted
  keep the light colours (`C610` error found by the checks, `C410` already there, `C310` simulated).

## ZPTP_SPLIT_VAL_BATCH_COPY v1.6 (deletion flag column)
- New ALV column *Deletion flag* (`GTY_OUT-DELFL`, after *Price ctrl*): the levels where the material is
  flagged for deletion (LVORM), for example `Client, Plant 8Q01, SLoc in 8P01, Valuation 8P01`: client
  (MARA), plant (MARC), storage location (MARD, any storage location of the plant) and valuation area
  (MBEW, any valuation type) of the source and target plants. Blank = not flagged. Read in
  `F_READ_MAT_INFO` (three `FOR ALL ENTRIES` selects, flagged rows only). Information only: nothing is
  blocked (batches flagged for deletion, MCHA-LVORM, are still left out as before).

## ZPTP_SPLIT_VAL_BATCH_COPY v1.5 (material type selection)
- New select-option `S_MTART` (material type, `GV_SEL_MTART TYPE MARA-MTART`) in block B1, after
  `S_CHARG`. `F_READ_BATCHES` joins MARA and keeps the batches of materials of these types;
  `F_FILE_LEFTOVERS` leaves out silently the file lines of materials of other types (a material unknown
  in MARA is still reported). Passed to the background job (`F_SUBMIT_JOB`). Blank = all types.
- Selection text `S_MTART` *Material type*.

## ZPTP_SPLIT_VAL_BATCH_COPY v1.4 (In file column)
- New ALV column *In file* (`GTY_OUT-INFILE`, after *File line*): Yes when the item has a file line
  (`GTY_ITEM-LINE` > 0: source batch matched by a file line, or file line found in no source batch),
  No for a source batch without file line. Set in `F_ITEM_TO_OUT`.

## ZPTP_SPLIT_VAL_BATCH_COPY v1.3 (material bands)
- `F_ALV_BANDS` (before the display and after each Post): sorts `GT_OUT` like the ALV (status group,
  material, batch), sets the status colour of every row (`F_SET_COLOR`) and gives the rows without one
  (ready, online) the colour of their material band: white `C200` / light grey `C210`, alternating at
  each change of material. Light blue is not used for the bands: it already means "already in the
  plant".

## ZPTP_SPLIT_VAL_BATCH_COPY v1.2 (material type, price control)
- `F_READ_MAT_INFO` (after `F_READ_BATCHES`): material type (MARA-MTART) and price control in the
  source plant (MBEW-VPRSV, header row with BWTAR blank: S standard price, V moving average price) of
  the materials of the source batches and of the file, buffered in `GT_MAT`; copied to the list by
  `F_ITEM_TO_OUT`.
- New ALV columns *Mat. type* (after Material) and *Price ctrl <source plant>* (after the split
  valuation column). The existing split-valuation column is now headed *Split val. <target plant>*.

## What changed in v1.41 (Direction block: Transfer mode / Backward mode)
- New block B9 *Direction*, first on the screen: radio buttons `P_FWD` *Transfer mode* (default) and `P_BWD`
  *Backward mode*, `USER-COMMAND dir`. In the code the choice is called the direction, to keep it apart from
  the stock type (`GV_XFER`, "transfer mode 1–4").
- `F_DIRECTION_SWITCH` (PAI, `AT SELECTION-SCREEN`, only for `SY-UCOMM = 'DIR'`): Backward → `P_WSRC` 8Q01,
  `P_WDST` 8P01, `P_NONSPL` + `P_NOFIL`; Transfer → 8P01 / 8Q01, `P_SPLIT`, `P_NOFIL` blank. Constants
  `GC_WERKS_OLD` / `GC_WERKS_NEW`. The plants stay editable.
- `AT SELECTION-SCREEN OUTPUT`: `P_SPLIT`, `P_NONSPL`, `P_NOFIL` display-only in Backward mode, and also
  `P_NOVT`, `P_NOQTY`, `P_FONLY`, `P_FQTY` (option 1 only, ignored by option 2), which `F_DIRECTION_SWITCH`
  clears.
- `F_CHECK_DIRECTION` (from `F_CHECK_SCREEN` and `START-OF-SELECTION`): Backward mode without option 2 +
  No input file → error (variant, job scheduled directly).
- List header line "Backward mode: stock back from plant … to plant …" and prefix BACKWARD in the
  run-parameter row (054). Transfer mode output unchanged.
- Transfer mode runs exactly as before: no proposal is applied unless the button is clicked.
- SE38 → Text elements: text symbol `B09` *Direction*; selection texts `P_FWD` *Transfer mode*, `P_BWD`
  *Backward mode*.

## What changed in v1.40 (valuation type check instead of Full / Direct mode)
- Radio buttons `P_FULL` / `P_DIR` (block B3) removed, replaced by the checkbox `P_NOVT` *Deactivate val.
  type check* (option 1, transfer modes 1–3). It skips check 3.3 (003) in `F_PROCESS_LINE` and in
  `F_ZERO_BATCH` (parameter `IV_VTCHK`, was `IV_FULL`); a material not split-valuated in the target plant
  is then posted without valuation type.
- The other two effects of the former Direct mode now come only from their own checkboxes: the quantity
  check 3.5 runs unless `P_NOQTY`; `F_CHECK_SAP_NOT_IN_FILE` runs unless `P_FONLY` or a reprocess run (its
  Direct-mode `RETURN` is removed). Former Direct = `P_NOVT` + `P_NOQTY` + `P_FONLY`.
- `GV_RUN_MODE` / log field `RUN_MODE`: D when `P_NOVT` applies, F otherwise (no DDIC change; earlier rows
  keep the old meaning). List header and run-parameter row (054): "valuation type check ON / OFF" instead
  of FULL / DIRECT.
- Variants and scheduled jobs with Direct mode: re-create them with the checkboxes. A variant that still
  holds `P_DIR` loads without it and runs with every check.
- SE38 → Text elements → Selection texts: delete `P_FULL`, `P_DIR`; add `P_NOVT` *Deactivate val. type check*.

## What changed in v1.39 (No input file, stock back from 8Q01 to 8P01)
- New checkbox `P_NOFIL` *No input file* in block B5, under option 2 (`USER-COMMAND nof`). Option 2 then
  reads no file (`F_PREPARE_NONSPLIT` skips `F_READ_INPUT` and the "No usable line" stop) and excludes
  nothing. Stock reading, checks 014 / 026 / 025, batch creation, ZPTP_SLOC_MAP and postings are unchanged.
- `F_CHECK_NOFILE`: ticked with option 1 → error; none of `S_MATNR` / `S_CHARG` / `S_MTART` filled →
  error (`*` in Material = every material on purpose). Mode 4 ignores the checkbox. Called from
  `F_CHECK_SCREEN` and again in `START-OF-SELECTION`, because a job scheduled directly (SM36, variant)
  skips the screen checks.
- `F_CHECK_SCREEN`: with the checkbox, the separator / path / file name / file existence checks are
  skipped, and a background job no longer needs a file on the application server.
- `AT SELECTION-SCREEN OUTPUT`: `P_FILE`, `P_SEP`, `P_SRV`, `P_LOC`, `P_NOFNM` are display-only when it is
  ticked.
- `F_SUBMIT_JOB` unchanged: `RS_REFRESH_FROM_SELECTOPTIONS` passes the checkbox to the job.
- List header and run-parameter row (054) show "no input file"; the "nothing to process" message no longer
  mentions the file.
- Moving stock back (8Q01 → 8P01) needs no other code change: the plants are parameters, and option 2
  handles a target plant without split valuation. The 301 carries no valuation type on the issuing side,
  and none on the receiving side for a non-split target. Customizing: ZPTP_SLOC_MAP entries for the pair
  8Q01 → 8P01. Not handled: a batch in the target plant flagged for deletion (used as it is).
- SE38 → Text elements → Selection texts: `P_NOFIL` *No input file (option 2)*.

## What changed in v1.38 (valuation type of batches without a file line)
- Scope: batches with stock in 8P01 and no line in the file: option 1, lines added by
  `F_CHECK_SAP_NOT_IN_FILE` (stock of the transfer mode > 0), and transfer mode 4 (project stock, no
  file). File lines, non-batch materials (v1.6 rule kept) and option 2 (non-split only, 025) are unchanged.
- Batch already in 8Q01 with a valuation type: that one, nothing is determined (was: 019 on a mismatch
  in option 1).
- Rule 1, material not split-valuated in 8Q01: no valuation type. Mode 4 now transfers these batches
  without valuation type (until v1.37 a valuation type was required, so they failed with 058 or 003).
- Rule 2, split-valuated: `F_DETERMINE_VALTYPE` reads the active `ZPTP_301_VALTYPE` entries with WERKS =
  8Q01 and MTART = material type, for (1) the fiscal year of the first posting date of the batch in 8P01
  (`F_READ_FIRST_MOVES`: MATDOC on `MATBF`, `RECORD_TYPE = 'MDOC'`, `REVERSAL_MOVEMENT` and `CANCELLED`
  blank), then (2) the fiscal year of the posting date `P_BUDAT` when there is no movement or no entry. Several
  active entries: error 064 (new message), no fallback. No entry: error 058 with the material, batch,
  both plants, material type and fiscal years tried. The batch is not created; the run goes on.
  Option 1: status E (bad line, `F_PROCESS_LINE`). Mode 4: status E through the new `F_PRJ_SKIP_TY`;
  the other mode 4 skips stay W.
- Replaces in option 1 the valuation type of the other batches of the material in the file and the first
  valuation type in 8Q01 (v1.6). In mode 4 it replaces the fiscal year of `P_BUDAT` and the generic
  entries (`F_VALTYPE_RULE` removed).
- `F_READ_VALTYPE_RULES`: once per run (`GV_VT_READ`). From `F_INIT` in mode 4, from
  `F_CHECK_SAP_NOT_IN_FILE` when a batch needs it. Reads the fiscal year variant of 8Q01 (T001W → T001K →
  T001-PERIV), the fiscal year of `P_BUDAT` (`GV_GJAHR_BUD`, replaces `GV_GJAHR`) and every active entry of
  8Q01 (`GT_VTRULE`, now non-unique on MTART + GJAHR). `F_FISCAL_YEAR` buffers `DATE_TO_PERIOD_CONVERT`.
  `F_PREPARE_PROJECT` reads the first movements, so online posting has them.
- Same rules as ZPTP_SPLIT_VAL_BATCH_COPY v1.9 (code duplicated, as for `F_EXTEND_BATCH`).
- SE91: create message 064 (see ZPTP_SPLIT_VAL_DDIC.txt).

## What changed in v1.37 (Simulation fields greyed out, not hidden, in Online mode)
- `AT SELECTION-SCREEN OUTPUT`: in Online mode `P_TEST` and `P_NOLOG` stay on the screen with
  `SCREEN-INPUT = '0'` (display-only) instead of `SCREEN-ACTIVE = '0'` (hidden). `P_NOLOG` is also
  display-only when `P_TEST` is unticked. Their values are kept; Online still clears `P_TEST` at
  `START-OF-SELECTION`, so both are ignored there.

## What changed in v1.36 (ATC: DELETE without WHERE)
- `F_CLEAR_LOGS` (option `P_CLR`): the two `DELETE FROM` without WHERE condition on ZPTP_MOV_EXEC and
  ZPTP_BATCH_EXT are intended (emptying the tables is the purpose of the option, guarded by S_TABU_NAM
  and a confirmation popup). Pseudo-comment `"#EC CI_NOWHERE` added on both statements; no change of
  behaviour.

## What changed in v1.35 (batch numbers with "," or ".")
- `F_RESOLVE_BATCH`: a file batch holding a comma or a full stop is looked up in MCHA (material +
  source plant + batch) as written, then with every "," and "." swapped (`LCL_HELP=>SWAP_PUNCT`,
  `TRANSLATE ... USING ',..,'`): 24.105 → 24,105.
  - Original found: used. Swapped value found too: W row, message 063 (possible duplicate batches).
  - Only the swapped value found: `CHARG` = SAP batch for every later step, `CHARG_FILE` = file batch,
    `PUNCT` = X.
  - Neither: the line fails (`BAD`, message 062 with both values), Material + Batch added to
    `GT_BADKEY`.
  - Other batches: leading-zero rule of v1.10, unchanged. The file is never changed.
- **DDIC:** two new fields in ZPTP_MOV_EXEC, `CHARG_FILE` (CHARG_D, batch as in the file) and `PUNCT_SUB`
  (XFELD, punctuation swapped), filled by `F_ADD_LOG` from `GTY_OUT`. Adjust the table in SE11 (append
  at the end, activate) **before** activating the program. Messages 062 and 063 to create in SE91.
- ALV: new columns *File batch* and *Punct. swapped*.
- ZPTP_SPLIT_VAL_BATCH_COPY v1.1: same rule in `F_MATCH_FILE` (pass 3, `F_SWAP_PUNCT`); duplicate warning
  in the item note; columns *File batch* and *Punct. swapped*; a file line found in neither form is an
  error item showing both values (`F_FILE_LEFTOVERS`).

## What changed in v1.34 (simulation without log)
- New checkbox `P_NOLOG` *Simulation without log* in block B8, below `P_TEST`, **ticked by default**.
  With `P_TEST` and `P_NOLOG` ticked, `F_FLUSH_LOGS` clears the buffered rows instead of writing them:
  nothing goes to ZPTP_MOV_EXEC or ZPTP_BATCH_EXT, the result is in the ALV list (spool in a job) only,
  and the RUN_ID sequence is not used up. Real runs always write their log.
- `P_TEST` has `USER-COMMAND tst`; `AT SELECTION-SCREEN OUTPUT` hides `P_NOLOG` in Online mode and makes
  it display-only when `P_TEST` is unticked. Run header and run log 054 show the log setting.
- Selection text `P_NOLOG`.

## What changed in v1.33 (only file items of the source plant)
- New checkbox `P_FONLY` *Only file items in src plant* in Run control (blank by default), option 1 only.
- `F_KEEP_FILE_ITEMS` (after `F_VALIDATE_LINES`, before `F_AGGREGATE_INPUT`): a usable file line stays
  only if its material is extended to `P_WSRC` (`GT_MARC`) and, with a batch, the batch exists in
  `P_WSRC` (MCHA, one `FOR ALL ENTRIES` select). Other lines are removed and logged with status X,
  message 061 (type W). Lines already rejected by a file check stay and are reported as before.
- `F_CHECK_SAP_NOT_IN_FILE` is skipped: SAP stock not in the file is not added (no 010 / 011 rows).
- Run header and run log 054 show it. Message 061 to create in SE91; selection text `P_FONLY`.
- Blank: unchanged. Option 2 (materials not in the file) and mode 4 (no file) ignore it.

## What changed in v1.32 (Simulation checkbox visible again)
- Fix of v1.29: `AT SELECTION-SCREEN OUTPUT` set `SCREEN-ACTIVE` with `COND #( ... THEN 0 ELSE 1 )`; the
  integer converted to the 1-character field gave `*`, which hid `P_TEST` in every mode. Now set with
  the text literals `'0'` / `'1'`.

## What changed in v1.31 (message class hidden)
- ALV column *Msg Class* (`MSGID`) hidden by default (`NO_OUT`); still in the field catalog, so it can be
  shown with the layout button, and still sorted on and written to ZPTP_MOV_EXEC.

## What changed in v1.30 (show only SAP variance >= 0)
- New checkbox `P_SVPOS` *Only SAP variance >= 0* in Run control (blank by default). `F_DISPLAY_ALV`
  removes the rows with a negative SAP variance after `F_ALV_DECORATE` and the `S_STAT` filter. Display
  only, like `S_STAT`: every line is still processed and logged in background mode; in Online mode the
  hidden lines are not listed, so they cannot be posted. Rows without SAP variance (run rows) stay.
- Selection text `P_SVPOS`.

## What changed in v1.29 (Simulation ignored in Online mode)
- `P_ONL` has `USER-COMMAND exm`; `AT SELECTION-SCREEN OUTPUT` hides `P_TEST` (and its label) when Online
  is selected. At `START-OF-SELECTION` `P_TEST` is cleared in Online mode, so a variant saved with
  Simulation ticked cannot turn the online postings into simulations. Online always posts for real; each
  Post asks for confirmation. Background keeps `P_TEST` as before.

## What changed in v1.28 (posted rows green with their success message)
- `F_ADD_LOG`: the warning of the line (`AUTOWARN`: 010 added from SAP stock, 057 already transferred,
  060 quantity forced) is no longer put in front of the message nor turns the message type into W on a
  row posted or simulated (status S / T): the row keeps its success message ("Material document …",
  "Simulation OK …") and type, in the ALV and in ZPTP_MOV_EXEC. Other rows keep the warning.
- `F_STATUS_COLOR` (used by `F_ALV_DECORATE` and `F_ALV_BANDS`): status first — E or message type E / A / I
  red, S / T green, W yellow — so a posted row is green even when it carries a message of type W.

## What changed in v1.27 (green SAP variance)
- `F_ALV_DECORATE`: a SAP variance of 0 or more adds a green cell colour (col 5, intensified, inverse) for
  `SAP_VAR`; negative stays red. Rows whose material + batch has neither stock nor quantity to transfer
  (no SAP variance calculated) and run rows get no colour.

## What changed in v1.26 (simulation checkbox)
- `P_TEST` *Simulation* moved from Run control to block B8 *Execution mode*, below `P_JOB`. Still ticked
  by default; no change of behaviour.

## What changed in v1.25 (background job checkbox)
- `P_JOB` *Run as background job* moved from Run control to block B8 *Execution mode*, below
  Online / Background. No change of behaviour (still refused with Online).

## What changed in v1.24 (whole-row red)
- `F_ALV_BANDS`: a red row (message type E / A / I) is coloured whole too (`C611`). The material band
  shows only on rows without a status colour (online R rows, run rows without status). The status cell
  colours (`CELLCOL`) and the red SAP Variance cell are unchanged.

## What changed in v1.23 (whole-row green / yellow)
- `F_ALV_BANDS`: a row in yellow (message type W) or green (status S / T, or message type S) is coloured
  whole (`C311` / `C511`), over the material band. Red (E / A / I) stays on the cells Status, Msg Type and
  Message, the rest of the row keeps the band. The red SAP Variance cell is kept on any row.

## What changed in v1.22 (SAP variance = stock - quantity to transfer)
- *SAP Variance* is now **SAP stock − quantity the run transfers**, per material + batch (+ WBS element
  in mode 4), whatever the posting status. SAP stock: `GT_STOCK-MFREE` (type moved, all storage
  locations, read at the start of the run); mode 4: `GT_PRJ_LOC`. Quantity transferred: sum of
  `GT_INPUT_RAW-MENGE` of the lines not rejected (`BAD` blank): file quantity, forced quantity
  (`P_FQTY`), or whole stock (option 2, mode 4). Replaces the v1.17 rule (stock − posted rows), so the
  value is known before posting (online R rows) and no longer depends on the row's *SAP Stock* (the
  055 rows of mode 3 no longer give a false negative). Red cell and warning when negative, as before.
- New helper `F_POSID` (WBS internal number → external key).

## What changed in v1.21 (batch management flag on every row)
- `F_FILL_XCHPF`: `XCHPF` is taken from the material master buffer `GT_MARC` (`BATCHMGD` of the source
  plant, else of the target plant) for every row with a material. Called by `F_ADD_LOG` (so the flag is
  also written to ZPTP_MOV_EXEC-XCHPF) and by `F_ALV_DECORATE` (rows not logged, such as the online
  ready rows). Before, only the rows that found SAP stock, or a few checks, set it.

## What changed in v1.20 (negative SAP variance warning)
- `F_ALV_DECORATE`: a negative SAP variance also appends `[WARNING: SAP variance <value> <unit>: more
  posted than the SAP stock read in plant <source> - check the stock (MMBE)]` to the message. ALV only:
  the tag is removed and set again at every recalculation (online postings), and ZPTP_MOV_EXEC keeps the
  original message.

## What changed in v1.19 (negative SAP variance)
- `F_ALV_DECORATE`: a negative SAP variance adds a red cell colour (col 6, intensified, inverse) for
  `SAP_VAR` to `CELLCOL`.

## What changed in v1.18 (material bands)
- `F_ALV_BANDS` (after every sort of `GT_OUT`): the row colour alternates between two light colours
  (`C200` / `C410`, constants of the form) at each change of material in the order shown; rows without
  material (run parameters) keep the default colour.
- The status colour (red E / A / I, yellow W, green S / T) moved from the whole row to the cells Status,
  Msg Type and Message: new field `GTY_OUT-CELLCOL` (`SLIS_T_SPECIALCOL_ALV`), layout `COLTAB_FIELDNAME`.

## What changed in v1.17 (SAP variance)
- ALV column *Variance* renamed *File Variance* (field `VARIANCE` and ZPTP_MOV_EXEC-VARIANCE unchanged).
- New ALV column *SAP Variance* (`GTY_OUT-SAP_VAR`, ALV only, not in ZPTP_MOV_EXEC): SAP stock (column
  *SAP Stock*) minus the quantity posted for the same material + batch (+ WBS element in mode 4), summed
  over its 301 rows with a document in status S, or T in a simulation (modes 2 / 3 in a simulation: the
  343 / 321 rows, the only movement simulated). 0 = the whole stock of the type moved has left the
  source plant. Calculated in `F_ALV_DECORATE`, now called before the status filter so that hidden rows
  still count, and again after each online posting. Blank on run rows (no material).

## What changed in v1.16 (post several lines)
- Online ALV, `POST`: every ticked line in state R (ready) or F (failed) is posted, after one
  confirmation, one after the other in file order (the order of background mode, which matters when
  several lines share a material + batch). Each line goes through `F_ONLINE_POST_LINE` (former body of
  the POST handler): same checks, posting, log and state rules as a single line. Ticked lines already
  posted / simulated or with nothing to post are skipped and counted in the confirmation and the summary
  message (posted, failed, failed reversal, skipped).

## What changed in v1.15 (execution mode block)
- `P_ONL` / `P_BGD` moved out of Run control into their own block **B8** *Execution mode*, first on the
  screen, Online listed above Background. Background stays the default. Text symbol `B08` to create.

## What changed in v1.14 (select a material by double-click)
- Online ALV: `F_USER_COMMAND` handles the double-click (`&IC1`) with `F_SELECT_MATERIAL`: every row of
  the material clicked is ticked, the other rows are unticked; a double-click on a material already
  fully ticked unticks it. Since v1.16 `POST` posts all the ticked lines. Nothing to add in SE41 (`&IC1` is
  the standard ALV double-click).

## ZPTP_SPLIT_VAL_BATCH_COPY v1.0 (all batches of the source plant)
The run is driven by the batches of the source plant, no longer by the file:
- `F_READ_BATCHES`: every batch of `P_WSRC` in MCHA (not flagged for deletion, within the new
  select-options `S_MATNR` / `S_CHARG`, blank = all) is one item. Batch management of both plants,
  split valuation in `P_WDST` (MBEW header row with `BWTTY`, same test as the migration), valuation
  types and the batches already in `P_WDST` are read once for those materials.
- `F_MATCH_FILE`: each file line is attached to its source batch (normalised batch first, then
  without leading zeros).
- `F_CHECK_ITEMS`: material extended to `P_WDST` and batch-managed in both plants. **Split-valuated**
  in `P_WDST`: the valuation type of the file line is used; no file line, no valuation type, several
  valuation types, or a type without MBEW segment → E, the batch is not copied. **Not split-valuated**:
  the batch is copied without valuation type (a type given by the file is ignored, noted in the message).
- `F_FILE_LEFTOVERS`: file lines not used (format error, batch not found among the source batches or
  flagged for deletion) are listed as E rows; lines outside `S_MATNR` / `S_CHARG` are left out.
- Existing batch in `P_WDST`: A when nothing is to do (same valuation type, or not split-valuated), E when
  its valuation type differs from the file.
- ALV: one row per source batch, new column *Split val.*, *File line* blank when the batch is not in the
  file; sorted by status, material, batch. Rows are identified by a hidden item number (`ID`).
- A file with the header only is accepted. New selection texts: `S_MATNR` *Material*, `S_CHARG` *Batch*.

## What changed in v1.10 (batch number with leading zeros)
- `F_RESOLVE_BATCH`, called after `F_NORMALISE_BATCH` and before the aggregation: a numeric batch of the
  file is normalised with leading zeros to 10 characters (`LCL_HELP=>NORM_BATCH`, `123` → `0000000123`)
  and matched first in that form against MCHA of the source plant (one `FOR ALL ENTRIES` read); when it
  does not exist, the batch without leading zeros (`LCL_HELP=>STRIP_BATCH`, `123`) is tried. The batch
  found replaces the file value for every later step. Neither found: the normalised batch is kept and the
  line ends in 006 as before. Non-numeric batches are compared as written (upper case).
- Same rule in `ZPTP_SPLIT_VAL_BATCH_COPY` v0.9 (`F_NORM_BATCH`, `F_STRIP_BATCH`; v1.0: `F_MATCH_FILE`),
  which replaces the v0.4 fallback (as written first, then completed with zeros). The ALV message notes
  when the batch used differs from the file value.

## What changed in v1.9 (project stock transfer)

Block B7: `P_XPRJ` (mode 4, `GC_XFER_PRJ`): batches in project stock (special stock Q) of the source
plant, transferred to the same WBS element in the target plant with a 301 Q. No input file.
- `F_PREPARE_PROJECT`: `MSPR` (`SOBKZ` = Q, `PRLAB` > 0, batch not blank) filtered by `S_MATNR`,
  `S_CHARG`, `S_MTART`; one `GT_INPUT_RAW` line per material + batch + WBS element (`PSPNR`), the stock
  per storage location in `GT_PRJ_LOC`; WBS external key from `PRPS-POSID` (`GT_WBS`).
  `F_APPLY_MAX_MATERIALS` and `F_CHECK_ALREADY_POSTED` run unchanged on these lines.
- `F_READ_VALTYPE_RULES` (from `F_INIT`): fiscal year of `P_BUDAT` in the company code of the target
  plant (T001W → T001K → T001-PERIV, `DATE_TO_PERIOD_CONVERT`), active `ZPTP_301_VALTYPE` rules of that
  year. `F_VALTYPE_RULE`: plant + type, plant, type, generic.
- `F_PROCESS_PROJECT`: target-plant material checks (014, 026), `F_PRJ_VALTYPE` (batch valuation type,
  else rule 058; MBEW segment check 003), storage-location mapping (024, 023), then the batch: created by
  `F_EXTEND_BATCH` (same logic as `ZPTP_SPLIT_VAL_BATCH_COPY`, classification not copied) or valuation
  type set by `F_SET_BATCH_VALTYPE` (`BAPI_BATCH_CHANGE`, 059), then `F_POST_301_PRJ` (`SPEC_STOCK` = Q,
  `VAL_WBS_ELEM`, `MOVE_VAL_TYPE`). Every failure: status W via `F_PRJ_SKIP`, next line.
- Reprocess errors in mode 4: material + batch with status E or W and no document in the previous sequence.
- ALV column *WBS element* (`POSID`, mode 4 only); in ZPTP_MOV_EXEC the WBS element is at the start of MSGTX.
- To verify in the sandbox: receiving WBS element of the 301 Q with `VAL_WBS_ELEM` only; `BAPI_BATCH_CHANGE`
  on `VAL_TYPE` of a batch of the target plant; the simulation of a 301 Q into a batch not yet created /
  without valuation type.
- New DDIC: table `ZPTP_301_VALTYPE`, messages 058, 059; selection text `P_XPRJ`.

## What changed in v1.0 (blocked and QI stock transfer)

Block B7: `P_XUNR` (mode 1, 301 only, default), `P_XBLK` (mode 2: 343 / 301 / 344), `P_XQI` (mode 3:
321 / 301 / 322, QI stock without inspection lot). `GV_XFER` holds the mode.
- `F_READ_SAP_STOCK` / `F_MOVE_QTY`: the allocation pool (`GT_STOCK_LOC`) and `GT_STOCK-MFREE` hold the
  stock of the mode (CLABS / CSPEM / CINSM, LABST / SPEME / INSME). Mode 3 subtracts the open
  inspection-lot quantity per material / batch / storage location (`F_READ_QI_LOTS`: QALS, `INSMK` = X,
  `LMENGEZUB` > 0). In modes 2 / 3 `GT_STOCK-MENGE` = the moved stock, block B6 is ignored.
- `F_POST_CHAIN`: movement 1 (`F_POST_STOCK_TYPE`, source plant, issuing locations), commit, 301
  (`F_POST_301`), commit, movement 3 (`F_POST_STOCK_TYPE`, target plant, mapped locations, target valuation
  type), commit (`F_COMMIT`, synchronous). 301 failed → reversal of movement 1 (344 / 322 in the source
  plant), status E. Movement 3 failed → status W, message with the manual action. Simulation: TESTRUN of
  movement 1 only.
- The post-commit update check of mode 1 is skipped in modes 2 / 3 (every document is committed in the
  chain). `F_DELETE_RUN` now refuses a RUN_ID holding any real document (status S or W, MBLNR filled).
- `F_VALIDATE_NO_BATCH` looks at all batch stock (CLABS / CSPEM / CINSM).
- To verify in the sandbox: 343 / 344 / 321 / 322 with GM code 04 and only plant / storage location /
  batch on the item; QALS fields `LMENGEZUB` (base unit?) and `LAGORTCHRG` (storage location); whether QM blocks a 321 when
  the material is QM-managed; the valuation type on the 344 / 322 item in the split-valuated plant.
- Text symbol `B07`, selection texts `P_XUNR`, `P_XBLK`, `P_XQI`.

## What changed in v0.9 (stock scope)

Block B6: radio buttons `P_ST1`..`P_ST5` (unrestricted / + blocked / + blocked + QI / blocked only /
QI only) and checkbox `P_NOQTY`. `F_READ_SAP_STOCK` now reads CLABS / CSPEM / CINSM (MCHB) and LABST /
SPEME / INSME (MARD); `F_SCOPE_QTY` returns the part in scope. `GT_STOCK-MENGE` holds the scope quantity
(quantity check 3.5, reconciliation), `GT_STOCK-MFREE` the unrestricted part; `GT_STOCK_LOC` stays
unrestricted per storage location (allocation and 301). The scope is a check scope: the 301 moves
unrestricted stock only (005 if the file asks for more). `P_NOQTY` skips check 3.5. Option 2 uses
`MFREE` as the quantity to move. Text symbol `B06` and the selection texts of the new fields to maintain.

## What changed in v0.8 (zero-stock batches)

Also in v0.8:
- **Units:** `F_CONVERT_UNIT` replaces the direct `CONVERSION_EXIT_CUNIT_INPUT`. The unit is no longer
  upper-cased up front (upper case turned μ into a capital Mu no unit knows); the variants as typed /
  upper case × micro sign U+00B5 / Greek mu U+03BC are tried in turn.
- **Local file:** `F_READ_LINES_LOCAL` uploads in `BIN` mode and decodes UTF-8, falling back to
  Windows-1252 (code page 1160), removes the BOM and the carriage returns. `GUI_UPLOAD` in `ASC` mode
  damaged μ / ρ through the GUI code page.
- **ALV:** sort by `SORT_KEY`, `STATUS` (separator line), `MSGID`, `MSGNO`, `MATNR`, `CHARG`; row colour
  through the hidden field `ROWCOLOR` (`INFO_FIELDNAME`): `C611` red for message type E / A / I,
  `C311` yellow for W, `C511` green for status T / S. The zebra layout was dropped (it hides the colour).
- **Messages 025 / 026** (option 2) and the removal of the outer frame `B0` / text symbol `T01`.
- **New programs:** `ZPTP_SPLIT_VAL_MIG_UPLOAD` and `ZPTP_SPLIT_VAL_BATCH_COPY` (see the functional spec, section 5b).

Checkbox `P_ZBAT` (both options): creates in the target plant the batches whose unrestricted
stock in the source plant is 0, without any movement. New form `F_ZERO_BATCH`, called from the
zero-quantity rule of `F_PROCESS_LINES`; option 2 adds the source-plant batches from MCHA.

## What changed in v0.7 (processing option)

New selection-screen block with two options. **1 Split Valuation Materials** (`P_SPLIT`,
default) is the previous behaviour. **2 Non split valuation materials** (`P_NONSPL`) transfers
the whole unrestricted stock of every source-plant material that is not in the input file:
missing batch created in the target plant, 301 posted, no valuation type read or posted. The
material must not be split-valuated in the target plant (message 025); batch management must
match in both plants (026). New form `F_PREPARE_NONSPLIT`; the rest of the processing
(`F_PROCESS_LINES`) is shared. Test run, restart and logs work for both options. Add text
symbol `B05` and the two selection texts, and messages 025 / 026 to the class.

## What changed in v0.6 (storage-location mapping)
| # | Change | Why |
|---|---|---|
| 41 | The receiving storage location of each 301 item is read from the new table `ZPTP_SLOC_MAP` (source plant + storage location → target plant + storage location) instead of reusing the issuing code. `MOVE_STLOC` and `LGORT_DST` carry the mapped location | The storage locations of 8Q01 do not necessarily have the codes of 8P01 |
| 42 | An issuing storage location without a mapping entry blocks the line with `ZPTP_SPLIT_VAL 024`; a mapped location missing in the target plant (`T001L`) blocks it with `023`. Both checks run after the allocation and before batch creation | Caught in simulation, and no batch is created in 8Q01 for a line that cannot be posted. There is deliberately no fallback to the same code |
| 43 | On execution the selection screen refuses a plant pair with no entry at all in `ZPTP_SLOC_MAP` | Fails at once instead of rejecting every line |

Later changes to the selection screen and the ALV (still under v0.6):

| # | Change | Why |
|---|---|---|
| 44 | `P_LGDST` removed | It was only checked, never used for posting |
| 45 | `S_STAT` (ALV status filter, blank = all) with an F4 help | Show only some statuses; display only, the log is complete |
| 46 | ALV grouped by status (T, S, E, W, Z, I, X); `MSGTY` and `NORMBAT` columns added | Simulated and posted lines first; all row information visible |
| 47 | Rows rejected before the allocation (002 to 005) and batch-extension failures show the source and mapped target storage locations | The ALV always shows where the stock is and where it goes |
| 48 | `P_CLR`: empties both log tables before the run | Restart from a clean log (needs `S_TABU_NAM`, confirmation) |
| 49 | Batch BAPIs called with a `BAPIBATCHKEY-MATERIAL` variable | Type mismatch dump in `F_EXTEND_BATCH` |

New DDIC objects: table `ZPTP_SLOC_MAP` and message `024` (see the DDIC file). Fill the table
(SM30) before the first simulation.

## What changed in v0.5 (naming conventions)
No change to the processing. Objects follow the Sysmex D-Project *ABAP Development Standards &
Naming Conventions* v1.2 with Work Stream ID **PTP** (MM, Appendix B of the standard).

| # | Change | Why |
|---|---|---|
| 28 | External objects renamed (table below) | Standard §3.2: `Z<WS_ID>_<name>` for reports, tables and message classes; `ZDE<name>` for data elements |
| 29 | Global types `TY_`/`TT_` → `GTY_`/`GTT_`; boolean methods `SEG_EXISTS` → `IS_SEGMENT_CREATED`, `IN_LIST` → `IS_IN_LIST` | Standard §3.3.1 (global structure/table types) and §3.3.4 (`IS_<adjective>` for boolean methods) |
| 30 | Code of `AT SELECTION-SCREEN` and `ON VALUE-REQUEST` moved to `F_CHECK_SCREEN` and `F_F4_FILE` | Standard §4.4.1: data declared in an event block is global; the variables are now local |
| 31 | Program header restructured to the comment block of Appendix A (Description, Context, Assumptions, Design decisions, Related developments); the change history is kept in git | Standard §4.5.1 |

| Object | Before (v0.4) | Now (v0.5) | Rule |
|---|---|---|---|
| Report | `ZHBM_SPLIT_VAL_PH1` | `ZPTP_SPLIT_VAL_MIG` | `Z<WS_ID>_<name>` |
| Log table | `ZLOT_MOV_EXEC` | `ZPTP_MOV_EXEC` | `Z<WS_ID>_<name>` (max. 16 characters) |
| Log table | `ZLOT_BATCH_EXT` | `ZPTP_BATCH_EXT` | `Z<WS_ID>_<name>` |
| Data elements | `ZLOT_RUN_ID`, `ZLOT_RUN_SEQ`, `ZLOT_RUN_MODE`, `ZLOT_STATUS` | `ZDELOT_RUN_ID`, `ZDELOT_RUN_SEQ`, `ZDELOT_RUN_MODE`, `ZDELOT_STATUS` | `ZDE<name>` |
| Domains | `ZLOT_RUN_MODE`, `ZLOT_STATUS` | unchanged | `Z<name>` (already compliant) |
| Message class | `ZHBM` | `ZPTP_SPLIT_VAL` | `Z<WS_ID>_<name>`; §4.10 asks for a dedicated class per large development |
| Package | — | `ZPTP_SPLIT_VAL` (suggested) | `Z<WS_ID>_<name>` |
| Transaction (if needed) | — | `ZPTP_SPLIT_VAL_MIG` | `Z<WS_ID>_<name>` |

Table field names (`RUN_ID`, `RUN_SEQ`, `RUN_MODE`, `STATUS`) are unchanged. Read strictly,
§3.2.11 (field = data element without the leading `ZDE`) would give `LOT_RUN_ID` etc.; the
shorter names are kept to avoid renaming every log field. Confirm this deviation with the
Development Lead, or rename the fields before the tables are created.

## Fixes from the first activation in the sandbox (v0.5)
Found while activating and running the report in the SAP sandbox. Items 32–36 are syntax or
runtime-type errors; item 37 is a functional bug in the quantity check.

| # | Change | Why |
|---|---|---|
| 32 | `POSNR` (table `ZPTP_MOV_EXEC`) and `GV_POSNR` typed `NUMC06` instead of `NUMC6` | Naming alignment. `NUMC06` must exist in the system: create it (NUMC, length 6) if it does not |
| 33 | `S_MATNR`, `S_CHARG`, `S_MTART` declared `FOR` the typed global fields `GV_SEL_MATNR`, `GV_SEL_CHARG`, `GV_SEL_MTART` | `FOR gt_stock-matnr` / `gt_marc-mtart` referred to tables without header line: syntax error |
| 34 | `F_F4_FILE`: `USER_ACTION` of `FILE_OPEN_DIALOG` received in a `TYPE i` field; the selected file read into a `FILE_TABLE` work area, then copied to `P_FILE` | Type conflicts with the method interface: syntax error |
| 35 | `F_F4_FILE`: `I_PATH` of `F4_DXFILENAME_TOPRECURSION` passed as a `DXFIELDS-LONGPATH` copy of `P_FILE` | `P_FILE` is a string: F4 on the application-server path dumped with `CALL_FUNCTION_CONFLICT_TYPE` |
| 36 | `F_EXTEND_BATCH`: empty typed fields `LV_NOID` (`SYMSGID`) and `LV_NONO` (`SYMSGNO`) passed to `F_ADD_EXT_LOG` instead of `SPACE` | Typed FORM parameters do not accept a 1-character literal: syntax error |
| 37 | Check 3.5: the variance is computed directly into `LS_OUT-VARIANCE` (`MENGE_D`) | The inline `DATA(lv_var)` of a subtraction was typed P(8,0): decimals were rounded, so a variance below 0.5 passed the check as a match and was logged as 0 |
| 38 | Selection screen wrapped in an outer frame `B0` titled `TEXT-T01` | Bold heading *STOCKS & BATCHES MIGRATION PROGRAM* (a comment line cannot be bold) |
| 39 | Selection texts rewritten as *label (technical name)*, within 30 characters | The screen showed the technical names: the text pool had not been maintained |
| 40 | References to the specification documents removed from the code and the documentation | Request |

If activation reports *unknown column name "RUN_ID"*, the active version of `ZPTP_MOV_EXEC` in
the system does not match the DDIC file (table not activated, or fields named differently).
The program itself reads the fields as specified.

## What changed in v0.4 (receiving storage location)
| # | Change | Why |
|---|---|---|
| 26 | Each 301 item is received in the storage location with the **same code** as its issuing location (`MOVE_STLOC = STGE_LOC`). `P_LGDST` is optional, only checked against `T001L` when filled, and not used for posting. `LGORT_DST` in the log is the actual receiving location (blank when nothing was posted) | Migration rule: stock keeps its storage location, only the plant changes |
| 27 | Every allocated storage location must exist in the target plant (`T001L`, buffered once), else the line is blocked with `ZPTP_SPLIT_VAL 023`. Allocation and this check now run **before** batch creation; if batch creation fails the allocated stock is given back | The error is caught in validation and in simulation, not by the BAPI at posting time, and no batch is created in 8Q01 for a line that cannot be posted |

## What changed in v0.3 (code review)
| # | Change | Why |
|---|---|---|
| 15 | Target valuation type passed in `MOVE_VAL_TYPE`; `VAL_TYPE` (issuing side) left blank | `VAL_TYPE` is the issuing side, and 8P01 is not split-valuated |
| 16 | A Material+Batch split over several valuation types is rejected (`ZPTP_SPLIT_VAL 016`); an existing target batch with another valuation type blocks the line (`ZPTP_SPLIT_VAL 019`) | With split valuation a batch carries one valuation type (`MCHA-BWTAR`) |
| 17 | Batch creation copies the source batch attributes (`BAPI_BATCH_GET_DETAIL`) and sets the valuation type; `RETURN` passed as a TABLES parameter; unreadable source batch → `ZPTP_SPLIT_VAL 020` | Keep expiry/production date and vendor batch; the default creation lost them |
| 18 | Direct Transfer Mode posts the valuation type only when the material is split-valuated in the target (`MBEW-BWTTY`) | The mode is meant for materials without split valuation |
| 19 | File unit converted to internal (`CONVERSION_EXIT_CUNIT_INPUT`, `ZPTP_SPLIT_VAL 017`) and required to equal the base unit (`ZPTP_SPLIT_VAL 018`); blank = base unit | `PC` vs `ST`; the reconciliation compares base-unit stock |
| 20 | Log rows written before every BAPI call and committed together with each posting; update failure after commit written back (`ZPTP_SPLIT_VAL 022`); inserted row count checked | A dump mid-run no longer leaves posted documents without a log |
| 21 | Simulation runs `BAPI_GOODSMVT_CREATE` with `TESTRUN = 'X'`, then rollback | The test run now checks the posting itself |
| 22 | `P_DEL`: `S_TABU_NAM` check; refused when the run holds posted documents | The log is the migration audit trail |
| 23 | Screen checks only on execution; `P_LGDST`/`P_BUDAT` checked there (and again at start for background jobs) instead of `OBLIGATORY` | Radio-button switch no longer raises errors; delete path needs neither field |
| 24 | `CONVERSION_EXIT_MATN1_INPUT` exceptions caught (`ZPTP_SPLIT_VAL 009`) | No dump on an over-long material number |
| 25 | MBEW of the target plant buffered once; MCHB filtered `CLABS > 0` in the DB; sorted look-up for the NO_BATCH stock check | Performance on full-plant volumes |

### To verify in the sandbox before the first real run
1. A 301 on a batch-managed, split-valuated material: the receiving batch gets the valuation type
   of `MOVE_VAL_TYPE`, and expiry/production date are present in 8Q01.
2. Batch level (plant / material / client): whether classification must be copied explicitly
   (`CLASS*` tables of `BAPI_BATCH_CREATE`) — not done in v0.3.
3. The `BAPIBATCHATT` fields copied from the source batch: exclude any that must not follow the
   batch (e.g. deletion flag, restricted status).
4. Simulation of a batch that does not yet exist in 8Q01: the `TESTRUN` posting may report the
   missing receiving batch, since batch creation is not simulated.
5. Material numbers longer than 18 characters: if extended material numbers are active, the
   BAPIs need the `*_LONG` fields.
6. Signatures of `BAPI_BATCH_GET_DETAIL` / `BAPI_BATCH_CREATE` in SE37 (RETURN as TABLES).

## Deployment order
1. Create package `ZPTP_SPLIT_VAL` (or the package the Development Lead assigns).
2. Create domains `ZLOT_RUN_MODE`, `ZLOT_STATUS` and data elements `ZDELOT_RUN_ID`,
   `ZDELOT_RUN_SEQ`, `ZDELOT_RUN_MODE`, `ZDELOT_STATUS`.
3. Create tables `ZPTP_MOV_EXEC`, `ZPTP_BATCH_EXT` and `ZPTP_SLOC_MAP` (column store, see the DDIC file); activate.
   Check that data element `NUMC06` exists (used by `POSNR`).
4. Create message class `ZPTP_SPLIT_VAL` (SE91) with the numbers listed in the DDIC file.
5. Create report `ZPTP_SPLIT_VAL_MIG` with the title *STOCKS & BATCHES MIGRATION PROGRAM*
   (Attributes), paste source, add the selection texts and text symbols below, activate.
   Table `ZPTP_SLOC_MAP` (step 3) and message `024` (step 4) must exist first. Generate its
   maintenance dialog (SE54) and fill it with SM30 for the plant pair 8P01 → 8Q01.
6. Transport requests follow Appendix C of the standard: `<Work Item ID> : <Work Item Description>`.

## Selection texts (SE38 → Goto → Text elements → Selection texts)
Without these entries the selection screen shows the technical names. Each text is
*label (technical name)* and stays within the 30-character limit of a selection text;
leave *Dictionary Ref.* unticked, otherwise SAP replaces the text with the data element label.

| Name | Text |
|------|------|
| P_ZBAT | Create batches with zero stock |
| P_XUNR | 1 Unrestricted stock |
| P_XBLK | 2 Blocked stock |
| P_XQI | 3 QI stock without insp. lot |
| P_XPRJ | 4 Project stock (Q) |
| P_NOQTY | Deactivate quantity check vs file |
| P_NOFNM | Deactivate file name check |
| P_FQTY | Force qty to source stock |
| P_BGD | Background - all lines |
| P_ONL | Online - post line by line |
| P_SVPOS | Only SAP variance >= 0 |
| P_FONLY | Only file items in src plant |
| P_NOLOG | Simulation without log |
| P_SPLIT | Split Valuation Materials |
| P_NONSPL | Non split valuation materials |
| P_WSRC | Source plant (P_WSRC) |
| P_WDST | Target plant (P_WDST) |
| S_MATNR | Material (S_MATNR) |
| S_CHARG | Batch (S_CHARG) |
| S_MTART | Material type (S_MTART) |
| P_BUDAT | Posting date (P_BUDAT) |
| P_SRV | Application server (P_SRV) |
| P_LOC | Local file (P_LOC) |
| P_FILE | Input file path (P_FILE) |
| P_SEP | Field separator (P_SEP) |
| P_RUNID | Run ID, blank=new (P_RUNID) |
| P_REPRC | Reprocess errors (P_REPRC) |
| P_FULL | Full validation (P_FULL) |
| P_DIR | Direct transfer (P_DIR) |
| P_TEST | Simulation (P_TEST) |
| S_STAT | ALV status (S_STAT) |
| P_DEL | Delete run ID (P_DEL) |
| P_CLR | Delete all logs before the run (P_CLR) |

Text symbols: `B01`=Organizational data,
`B05`=Processing option, `B07`=Stock type transferred, `B02`=Input file, `B03`=Run control, `B04`=Maintenance,
`B08`=Execution mode.

Program attribute *Title* (SE38 → Attributes, shown in the window title bar):
`STOCKS & BATCHES MIGRATION PROGRAM`.

## Scope restrictions
`S_MATNR`, `S_CHARG` and `S_MTART` are optional and narrow both the stock selection and the
input file. `S_MTART` is evaluated against `MARA-MTART` through the `GT_MARC` buffer.

`F_READ_MARC` deliberately reads MARC **without** the material-type restriction: keeping the
type of every material of the plant is what lets the program distinguish a material left out
by `S_MTART` (dropped silently, a deliberate scope choice) from one that is not extended to
the plant (reported by `ZPTP_SPLIT_VAL 006` / `ZPTP_SPLIT_VAL 014`). Restricting the SELECT would collapse the
two cases into one misleading message.

With any of the three set, the "SAP stock not in input file" reconciliation only covers the
selected scope.

## Input file layout
Flat text file, one record per **Material / Batch / Valuation type**:

| Property | Rule |
|---|---|
| Separator | `P_SEP`, default `;` — must not occur inside a value (no quoting/escaping) |
| Fields | At least 5, fixed order; fewer → `ZPTP_SPLIT_VAL 009`, extra fields ignored |
| Header | Line 1 skipped when its 4th field is non-numeric or it has fewer than 5 fields; a file without one is fine |
| Encoding | App-server default code page (`ENCODING DEFAULT`) — **no BOM** |
| Line endings | Those of the app server — transfer in **text** mode, or a stray `CR` lands in the UoM |
| Empty lines | Ignored anywhere |
| Blanks / case | Trimmed; `CHARG`, `BWTAR`, `MEINS` upper-cased; `MATNR` via `CONVERSION_EXIT_MATN1_INPUT` |
| Decimals | `.` or `,`; no thousands separator |

```
MATNR;CHARG;BWTAR;QUANTITY;UOM
100234;0000004711;VT01;150,000;KG     <- one valuation type per batch
100234;0000004712;VT02;80,000;KG     <- another batch, another valuation type
200987;NO_BATCH;VT01;1250,000;PC      <- not batch-managed, declared
300555;;VT02;0,000;L                  <- blank batch (non-batch material, not verified); zero qty -> status Z
```

Per-field rejections: `MATNR`/`BWTAR` missing or material number not convertible → `009`;
quantity non-numeric → `007`, negative → `008`; unit unknown → `017`, not the base unit → `018`;
batch with several valuation types → `016` (zero-quantity lines are not counted); no stock →
`006`; segment missing in target plant → `003`.

A blank batch is not the same as `NO_BATCH`: it is not verified against the material master. On
a non-batch-managed material it is the normal case; on a batch-managed material it finds no
stock (MCHB is read per batch) and the line ends in `006`.

**Not in the file:** storage location, plants, movement type, posting date. The issuing
locations come from the stock, the rest from the selection screen, and the movement type is
always 301 — so adding a column changes nothing without a code change.

## Storage locations (v0.2, receiving side v0.6)
The input file carries no storage location. Stock is read **per `LGORT`** (`MCHB` / `MARD`)
and each input line is allocated over the issuing storage locations that hold the stock,
**largest remaining first**, from a pool shared by all valuation-type lines of the same
Material+Batch — so the same quantity is never issued twice. One material document is posted
per input line, with **one item per issuing storage location** (`STGE_LOC`).

**Receiving storage location (v0.6).** The receiving storage location of each item is read
from table `ZPTP_SLOC_MAP` with key source plant + issuing storage location + target plant
(buffered once per run in `GT_SLOC_MAP`), and posted in `MOVE_STLOC`. Several issuing
locations may map to the same receiving one. For each allocated issuing location:

- no mapping entry → the line is blocked with status `E` / `ZPTP_SPLIT_VAL 024`;
- mapped location missing in 8Q01 (`T001L`) → status `E` / `ZPTP_SPLIT_VAL 023`.

Nothing is posted for a blocked line, even when only one of its storage locations fails. The
checks run right after the allocation and before batch creation, so they also show up in a
simulation run. `P_LGDST` has been removed from the selection screen: the receiving location
comes only from `ZPTP_SLOC_MAP`. Up to v0.5 the receiving location had the same code as the issuing one.
A line rejected before the allocation (messages 002 to 005) is logged by `F_ADD_LOG_LOC`, one row
per issuing storage location holding stock, with the mapped receiving location, so the ALV shows both.

One `ZPTP_MOV_EXEC` row is written per item.

If the line cannot be covered by the remaining stock, nothing is posted and the record is
logged with status `E` / `ZPTP_SPLIT_VAL 005` — a partial issue is never performed.

> Allocation rule to confirm with the business: largest-first (implemented) vs pro rata.

## Processing logic
- **3.1 Stock identification** — reads unrestricted stock in 8P01 per storage location:
  batch-managed materials from `MCHB-CLABS`, non-batch materials from `MARD-LABST`;
  batch-management flag `BATCHMGD` = `MARC-XCHPF` of 8P01 **or** `MARA-XCHPF`. Quality,
  blocked and special stock are **not** read.
- **3.2 Presence in input file** — a Material/Batch present in SAP but absent from the file
  is checked against the target plant: if a valuation-type segment already exists there
  (`MBEW`), it's flagged **inconsistent** (status `I`, `ZPTP_SPLIT_VAL 010`), logged, and not
  processed; otherwise it is logged as skipped (status `X`, `ZPTP_SPLIT_VAL 011`). Runs in Full
  Validation Mode only, and not on a `P_REPRC` run. Stock of a material or Material+Batch
  already blocked by a line check (`013`–`016`, `018`) is not reported a second time.
- **3.3 Valuation-type validation** — for each file record, the BWTAR valuation segment must
  exist in the target plant (`MBEW`, BWKEY = target plant); otherwise error (status `E`),
  record excluded.
- **3.4 Batch creation** — batch-managed materials only: if the batch is missing in the
  target plant it's created by extension with `BAPI_BATCH_CREATE` + `BAPI_TRANSACTION_COMMIT`,
  carrying the attributes of the source batch (`BAPI_BATCH_GET_DETAIL`) and the target
  valuation type. If it already exists with another valuation type the line is blocked
  (`ZPTP_SPLIT_VAL 019`). A failed creation blocks the transfer. Each attempt is logged in
  `ZPTP_BATCH_EXT`; the result is memorised per Material+Batch for the run, so a batch is
  extended once even when several lines refer to it.
- **3.5 Quantity validation** — file total per Material+Batch must equal available
  unrestricted SAP stock; mismatch blocks (status `E`). **Zero-quantity** file lines post no
  movement (status `Z`).
- **3.6 Stock transfer** — storage-location allocation, then `BAPI_GOODSMVT_CREATE`
  (mvt 301, GM code 04) + commit; one document per input line, one item per issuing storage
  location; batch fields filled only when applicable; target valuation type in
  `MOVE_VAL_TYPE`; receiving `MOVE_STLOC` is the location mapped in `ZPTP_SLOC_MAP` for
  each item (`ZPTP_SPLIT_VAL 024` when unmapped), which must exist in the target plant
  (`ZPTP_SPLIT_VAL 023`); both checked before batch creation. Posting date from `P_BUDAT`. The document and its log rows are committed
  in the same LUW.
- **4. Logging** — every record written to `ZPTP_MOV_EXEC` (RUN_ID, sequence, mode, testrun,
  material/batch, plants, storage locations, BWTAR, qty, posting date, doc/year, status,
  `MSGID/MSGNO/MSGTX`); batch extensions to `ZPTP_BATCH_EXT`. The ALV mirrors `ZPTP_MOV_EXEC`.

**Order of the checks for one line** (`F_PROCESS_LINES`): blocked by a line check → zero
quantity (`Z`) → no stock (`006`) → *Full mode only:* segment (`003`), quantity (`004`) →
allocation (`005`) → receiving storage locations (`024`, `023`) → batch extension (`019`, `020`, BAPI
message) → 301 posting. The first failure ends the line.

## Batch column (v0.2)
The column carries one of three things, and the program treats them differently.

### `NO_BATCH` — a declaration
`NO_BATCH` (also `NOBATCH`, `NO-BATCH`, `NO BATCH`, case-insensitive — constant
`GC_NO_BATCH`) states that the material is **not batch-managed in the source plant nor in the
target plant**. It is the agreed convention, so it raises **no warning**. The program:

1. verifies the declaration three ways in `F_VALIDATE_NO_BATCH`, which runs before the
   aggregation because the declaration decides how the line is posted:
   - `MARC-XCHPF` of the **source** plant and of the **target** plant,
   - `MARA-XCHPF`, the client-level indicator — a material flagged only at client level
     would otherwise be classified as non-batch (the derived field `BATCHMGD` is
     `MARC-XCHPF = 'X' OR MARA-XCHPF = 'X'` and is what every check in the program uses),
   - the stock itself: no unrestricted batch stock may exist in `MCHB` for the source plant,
     which catches a material whose batch indicator was removed after batches were created;
2. **creates no batch** in the target plant — `BAPI_BATCH_CREATE` is not called;
3. posts the 301 with the **valuation type only**: `MOVE_VAL_TYPE` is set (receiving side,
   `VAL_TYPE` stays blank as for every line), `BATCH` and `MOVE_BATCH` are left empty;
4. reconciles the quantity against `MARD-LABST` and allocates it over the source storage
   locations like any other non-batch line.

A declaration contradicted by the material master blocks the line before anything is posted:
`ZPTP_SPLIT_VAL 013` when the material is batch-managed in either plant (the message quotes both
indicators), `ZPTP_SPLIT_VAL 014` when it is not extended to one of them, `ZPTP_SPLIT_VAL 015` when batch stock
exists in 8P01 despite the master data. The material is then excluded from the "SAP stock not in file"
reconciliation, so the run reports the real cause once instead of a missing-stock message
plus an inconsistency.

### A placeholder — a tolerated deviation
`N/A`, `NA`, `NONE`, `NULL`, `-`, `--`, `#`, `.` (constant `GC_DUMMY_BATCH`) are reduced to
blank and **do** raise the `ZPTP_SPLIT_VAL 012` warning, since they are not the agreed convention.

### Anything else
`F_NORMALISE_BATCH` clears **any** remaining batch value carried by a material that is not
batch-managed in 8P01 (`BATCHMGD` off), which catches a convention nobody declared; that also raises
`ZPTP_SPLIT_VAL 012`. On a batch-managed material a non-blank value is taken as a real batch number.

One `ZPTP_SPLIT_VAL 012` row per run reports how many lines were normalised, and each affected record
carries "(batch value normalised to blank)" in its message.

### Leading zeros (v1.10)
A numeric batch number is matched normalised with leading zeros first (`0000000123`), then without
them (`123`), against the batches of 8P01 (`F_RESOLVE_BATCH`). A CSV saved from Excel that lost the
zeros is therefore still matched.

## Input validation (v0.2)
Unusable file lines are **rejected and logged** with status `E` instead of being dropped
silently: layout error (`ZPTP_SPLIT_VAL 009`), non-numeric quantity (`ZPTP_SPLIT_VAL 007`), negative quantity
(`ZPTP_SPLIT_VAL 008`). Line 1 is treated as the header and skipped when its quantity is not numeric.
An input line whose Material+Batch has no unrestricted stock in the source plant is reported
as `ZPTP_SPLIT_VAL 006`, not as a quantity mismatch.

The selection screen checks both plants against `T001W`, refuses source = target, checks
requires a separator, and verifies that the input file is
readable before the run starts.

## Execution modes (sec.5)
- **Full Validation Mode** (`P_FULL`, default) — runs all checks 3.2–3.5; only fully valid
  records are transferred.
- **Direct Transfer Mode** (`P_DIR`) — bypasses the validation logic (presence, valuation
  segment, quantity reconciliation) and posts directly; intended for materials that do not
  yet have Split Valuation active in the target plant; the "SAP stock not in file"
  reconciliation is skipped too. Batch creation still runs. The
  valuation type of the file is posted only when the material is split-valuated in the target
  plant; otherwise the 301 carries none and the record says so. The line-level checks (unit of
  measure, one valuation type per batch, NO_BATCH) still apply, and so do zero quantity (`Z`),
  no stock (`006`), allocation (`005`) and receiving storage location (`024`, `023`).

## RUN_ID & restart (sec.6)
Each run uses a `RUN_ID` (entered, or auto-generated `HBM<date><time>` when blank) plus an
incremental `RUN_SEQ` (001, 002, …) computed automatically from prior rows. With **Reprocess
error lines only** (`P_REPRC`) set on an existing RUN_ID, only records that ended in status
`E` in the previous sequence are re-processed. Full history is preserved.

Status `I` records (SAP stock absent from the file while a target segment exists) **cannot**
be recovered this way — they carry no valuation type and are by definition not in the file.
Complete the input file and start a **full** run; the program issues an information message
when the previous sequence holds status `I` rows. The "SAP stock not in file" reconciliation
is skipped entirely on a `P_REPRC` run, since the input set is then a deliberate subset.

## Simulation vs real (sec.7)
`P_TEST` (TESTRUN, default ON) performs all reads/validations, reads the source batch, and
calls `BAPI_GOODSMVT_CREATE` with `TESTRUN = 'X'` followed by a rollback, so the posting
itself is checked **without** any database change; rows are logged with status `T`, or `E`
with the BAPI message; the material document column shows `SIMULATED`. Batch creation is not
simulated (the batch row in `ZPTP_BATCH_EXT` has status `T`). Uncheck to post.

## Maintenance — delete a RUN_ID (sec.5)
`P_CLR` (`F_CLEAR_LOGS`) empties `ZPTP_MOV_EXEC` and `ZPTP_BATCH_EXT` before `F_INIT`, so the
sequence restarts at 001. It checks `S_TABU_NAM` (activity 02) on both tables, asks for confirmation
(skipped in background) and, unlike `P_DEL`, also removes the rows of runs that posted documents.
It is refused together with `P_REPRC` and stops the run when not authorised or cancelled.

`P_DEL` + a `RUN_ID` deletes that run's rows from `ZPTP_MOV_EXEC` and `ZPTP_BATCH_EXT` only
(after a confirmation popup). No stock movement, no impact on SAP standard data. Requires
`S_TABU_NAM` (activity 02, table `ZPTP_MOV_EXEC`) and is refused when the run holds posted
documents (status `S`, not a test run): the log of real postings is the audit trail.

## Assumptions / to confirm
- **Valuation level = plant**, so `MBEW-BWKEY` = target plant. If your system valuates at
  company-code level, pass the valuation area instead of `p_wdst` as `IV_BWKEY` to
  `lcl_help=>load_mbew`, `is_segment_created` and `is_split_valuated`.
- `BAPI_BATCH_CREATE` receives the attributes of the source batch plus the target valuation
  type; classification is not copied (see "To verify in the sandbox").
- Stock is read for the `s_matnr` / `s_charg` / `s_mtart` scope in 8P01; for the 3.2 "SAP not
  in file" check to be complete, run without those filters (heavier) or filter deliberately.
- Quantities must be in the material base unit: the file unit is converted to the internal
  unit and checked against `MARA-MEINS` (`ZPTP_SPLIT_VAL 017` / `ZPTP_SPLIT_VAL 018`); a blank unit is read as
  the base unit.
- One valuation type per batch: a batch split over several valuation types is rejected
  (`ZPTP_SPLIT_VAL 016`). HBM to confirm the rule for such batches (correct the file, or new batch
  numbers).
- Authorization: the posting BAPIs run their own checks; `P_DEL` checks `S_TABU_NAM`. A
  report-level check (e.g. `S_TCODE` / a custom object) to be added per your security model.
- Receiving storage location from `ZPTP_SLOC_MAP` (v0.6). Every issuing storage location
  holding stock in 8P01 needs an entry, and every mapped location must exist in 8Q01; run a
  simulation first — gaps show as `ZPTP_SPLIT_VAL 024` (no mapping) or `023` (not in 8Q01).
- Allocation rule largest-first; pro rata would split a line across more items and can
  introduce rounding on UoM with decimals.
- Placeholder list for the batch column (`GC_DUMMY_BATCH`) to be confirmed against the actual
  HBM extract; a value that is neither blank nor in the list is still caught by the
  `MARC-XCHPF` safeguard for non-batch materials, but would be taken as a real batch on a
  batch-managed one.
- The batch-management test is `MARC-XCHPF = 'X' OR MARA-XCHPF = 'X'`, evaluated per plant
  and exposed as `GT_MARC-BATCHMGD`. Confirm with HBM which indicator their material master
  actually maintains.

## Development standards not yet met
The v0.5 pass covers naming. The following points of the customer standard remain open and need
either a code change or a breach approval from the Integration and Development Lead:

- **Hard-coded texts (§2.2, §4.11).** Selection-screen messages, log texts and ALV column headers
  are string literals. They should become text symbols and `ZPTP_SPLIT_VAL` messages
  (`MESSAGE ... INTO`), which also makes `MSGTX` translatable and `MSGID`/`MSGNO` exact.
- **Local classes instead of FORMs (§4.3, §4.4.1).** The report is FORM-based; the standard
  asks for local classes and methods.
- **ALV (§4.11, §4.12).** `REUSE_ALV_GRID_DISPLAY` with a hand-built field catalog; the
  standard asks for OO/factory ALV (`CL_SALV_TABLE`) on a DDIC structure (`ZS<name>`) typed
  with standard data elements, so the headers are translated.
- **Report-level authorization check (§4.20.1).** Only `P_DEL` checks `S_TABU_NAM`; a check
  on execution (e.g. an authorization object `ZPTP_<name>` or `M_MSEG_WWA` on the plants) is
  still to be agreed with the security team.
- **Online documentation (§4.5.2)** for the report in SE38, and message long texts (§4.10).
- **`TYPE-POOLS`** is obsolete and can be removed once the code is checked in the system.

## ALV status filter (S_STAT)
`S_STAT` is a select-option on the status codes of the ALV (S, E, W, T, Z, X, I). Blank shows every
row. `F_DISPLAY_ALV` deletes the rows that do not match before displaying, so the filter concerns
the display only: the rows are already logged in `ZPTP_MOV_EXEC`. When nothing matches, a message
is shown instead of the list. `F_F4_STATUS` provides the F4 help (value list with meanings in a
`DD07V` table, because the help function reads dictionary field information; multiple choice: the
first value goes in the field, the others are appended to `S_STAT`).

## ALV order and columns
`F_DISPLAY_ALV` sets `SORT_KEY` (hidden) from the position of the status in `TSEWZIX` (unknown = 9),
sorts `GT_OUT` STABLE by `SORT_KEY`, message, material, batch and storage location, and passes the same
keys as the ALV sort (`STATUS` with a separator line), so the rows are grouped by status with T and S first.
`ROWCOLOR` (hidden) carries the row colour. All fields of `GTY_OUT` are displayed except `SORT_KEY`, including
`MSGTY` and `NORMBAT`.

## Utility report (ZPTP_SPLIT_VAL_MIG_UTILITY)
**v0.6:** non-batch-managed materials (MARD stock) are written with `NO_BATCH` in the batch column
instead of a blank (constant `GC_NO_BATCH`, `F_BUILD_FILE`). The migration therefore verifies the
declaration against the material master of both plants and the batch stock (013 / 014 / 015) instead
of accepting a blank unchecked. The ALV still shows a blank batch, with *Not batch-managed* ticked.

**v0.5:** valuation type (`F_FIND_BWTAR`), always from plant 2:
- material not split-valuated in plant 2 (MBEW header row with `BWTAR` blank has no `BWTTY`, same test as
  ZPTP_SPLIT_VAL_MIG): `BWTAR` blank, the line is written (one line per batch, plant-level quantity, i.e.
  storage locations summed) with the message "Not split-valuated in plant …";
- split-valuated, batch-managed: `MCHA-BWTAR` of the batch in plant 2. Batch missing in plant 2, batch
  without valuation type, or valuation type without MBEW segment in plant 2: red, not in the file;
- split-valuated, not batch-managed: first valuation type in ascending order with `MBEW-STPRS <> 0`
  (alphabetical: MBEW has no creation date). None: red, not in the file.

ALV: columns *Not batch-managed* (`NOBAT`) and *Not split-valuated* (`NOSPLT`), row colour (`T_COLOR`)
orange for not split-valuated, blue for not batch-managed (orange wins when both apply); the legend is in
the list header. Note: lines with a blank `BWTAR` are rejected by option 1 of the migration (3.3), and
the materials they carry are excluded from option 2.

**v0.4:** block *Execution mode*. `P_ONL` *Online* (default) is unchanged: save dialog, download to the
PC. `P_BGD` *Background*: F8 schedules the report as job `ZPTP_SPLIT_VAL_UTIL`, started immediately
with the same selection (`F_SUBMIT_JOB`: JOB_OPEN / SUBMIT VIA JOB / JOB_CLOSE, same pattern as
ZPTP_SPLIT_VAL_BATCH_COPY v0.7; releasing needs S_BTCH_JOB, otherwise release it in SM37). The job
writes the file with `OPEN DATASET ... IN TEXT MODE ENCODING UTF-8` (`F_WRITE_SERVER_FILE`) to the
directory `P_DIR` (input only in background mode, default `/tmp`; F4 opens a
directory browser, `F_F4_DIR`: sub-directories read with the kernel calls `C_DIR_READ_START/NEXT/FINISH` (type *directory*, no authorization check on the listing, S_DATASET is checked when the job writes the file; `SUBST_GET_FILE_LIST` does not exist on the system), lines
"Use this directory" and ".." on top, cancel keeps the field; `F4_DXFILENAME_TOPRECURSION` is not used
for the reason given in BATCH_COPY v0.6), name
`ZPTP_SPLIT_VAL_<plant1>_<plant2>_<stock>_<date>_<time>.csv`. The full path is in the job log; the ALV
goes to the job spool. Download with CG3Y (transfer format ASC), or read it directly in
ZPTP_SPLIT_VAL_MIG with the application-server option. A file that cannot be written (S_DATASET,
directory missing) cancels the job. `P_TEST` applies: test mode writes no file. Checks on execution:
background mode without test needs `P_DIR`; scheduling the online mode as a job (F9) without test is
refused, as a job cannot open the save dialog.

**v0.3:** option 4 *QI stock in inspection lot* (`P_XQIL`): QUANTITY = the QI stock held by open
stock-relevant inspection lots (CINSM / INSME minus the QI without lot of option 3, i.e. QALS-LMENGEZUB
capped at the QI stock), per storage location. Columns: Quantity (in lots, in the file) and QI total;
QI in lots is hidden (same as Quantity). Batches with QI stock but no lot quantity are listed in yellow
"No QI stock in inspection lots, not included". Default file name `..._QI_LOT_<date>.csv`. For analysis
and reconciliation only: the migration does not transfer QI stock held by inspection lots.

**v0.2:** block *Stock to extract* (`P_XUNR` / `P_XBLK` / `P_XQI`), same choice as the transfer mode of
the migration: QUANTITY = unrestricted (CLABS / LABST), blocked (CSPEM / SPEME) or QI without inspection
lot (CINSM / INSME minus QALS-LMENGEZUB of open stock-relevant lots, per storage location LAGORTCHRG). In
modes 2 / 3 batches holding none of that stock are not listed. The default file name carries the stock
type. Texts are set in INITIALIZATION (no text elements to maintain).

Builds the CSV input file `MATNR;CHARG;BWTAR;QUANTITY;UOM` from SAP: unrestricted stock of plant 1
(default 8P01, MCHB per batch, MARD for non-batch materials), valuation type of plant 2 (default
8Q01; up to v0.4 the first MBEW type in ascending order, see v0.5). Test mode (default on) shows the ALV only; otherwise a
save dialog downloads the file. Selection: plants, `S_MATNR`, `S_CHARG`, `P_ZERO` (include
zero-quantity lines), `P_INCL` (ALV shows only the rows included in the file; the file itself is
not affected), `P_TEST`. The ALV shows every row read with a status (S written, Z zero quantity,
E left out with a message) and the column *New batch in P2*, ticked when the batch exists in
plant 1 and has no `MCHA` record in plant 2. This column is for the ALV only and is not in the file.
The UOM column of the file is written in the logon language (`CONVERSION_EXIT_CUNIT_OUTPUT`, for
example PC instead of ST); the migration report converts it back on load.
