*&---------------------------------------------------------------------*
*& Report  ZPTP_SPLIT_VAL_MIG
*&---------------------------------------------------------------------*
*& Project : HBM - Split Valuation migration
*& Scope   : Clearing of batch stocks / Inter-plant transfer
*& Version : v1.41
*& Package : ZPTP_SPLIT_VAL        Message class: ZPTP_SPLIT_VAL
*&
*&---------------------------------------------------------------------*
*& Description
*&---------------------------------------------------------------------*
*& Transfer unrestricted stock of batch-managed AND non-batch materials
*& from source plant 8P01 to a newly created plant where Split Valuation
*& is active, using movement type 301. Quantities and the
*& material/batch/valuation-type mapping come from the HBM Valuation Type
*& Input File.
*&
*& Processing:
*&   3.1 Read SAP stock in 8P01 (unrestricted only), PER STORAGE LOCATION;
*&       flag batch mgmt.
*&   3.2 Presence in input file. Material/batch in SAP but NOT in file:
*&       if a valuation-type segment already exists in target plant ->
*&       inconsistency -> error logged, record not processed.
*&   3.3 Valuation-type (BWTAR) segment must exist in target plant,
*&       else error and record excluded.
*&   3.4 Batch creation in target plant (batch-managed only) via
*&       BAPI_BATCH_CREATE + BAPI_TRANSACTION_COMMIT, with the attributes
*&       of the source batch and the target valuation type. One valuation
*&       type per batch. Failure blocks 301.
*&   3.5 Quantity validation: file total per Material+Batch must equal
*&       available unrestricted SAP stock. Mismatch blocks. Zero-qty
*&       lines post no movement.
*&   3.6 Storage-location allocation, then post 301 with
*&       BAPI_GOODSMVT_CREATE (one document per input line, one ITEM per
*&       issuing storage location) + BAPI_TRANSACTION_COMMIT. Each item
*&       is received in the target storage location given by the
*&       mapping table ZPTP_SLOC_MAP (source plant + storage location ->
*&       target plant + storage location), which must exist in the
*&       target plant (T001L). The allocation and these checks run
*&       before batch creation.
*&   4.  Log every record in ZPTP_MOV_EXEC (one row per line and
*&       issuing storage location).
*&
*& Processing option (v0.7) - selection screen block B5:
*&   - 1 Split Valuation Materials (P_SPLIT, default): behaviour above,
*&     driven by the input file.
*&   - 2 Non split valuation materials (P_NONSPL): the input file is read
*&     only to know which materials it carries. Every material with
*&     unrestricted stock in the source plant that is NOT in the file is
*&     transferred with its whole unrestricted stock: batch created in
*&     the target plant (batch-managed only), then 301. The material must
*&     not be split-valuated in the target plant (ZPTP_SPLIT_VAL 025) and
*&     no valuation type is read or posted. Test run, RUN_ID / restart
*&     and logging work as for option 1; P_NOVT is ignored (the checks
*&     of option 2 always run; v1.40, was P_FULL / P_DIR).
*&
*& Zero-stock batches (v0.8) - P_ZBAT, both options: the batch is created
*&   in the target plant (if missing) although the unrestricted stock in
*&   the source plant is 0; no movement is posted.
*&   Option 1: file lines with quantity 0 and a batch (valuation type of
*&   the line, 3.3 check in Full mode). Option 2: batches of the source
*&   plant (MCHA, not flagged for deletion) with no unrestricted stock, for
*&   materials not in the file. Without P_ZBAT a zero line stays status Z.
*&
*& Quantity check (v0.9, v1.7) - the file is compared with the stock the
*&   run moves (unrestricted, blocked, or QI without inspection lot, see
*&   the transfer mode). The stock-scope block B6 of v0.9 was removed in
*&   v1.7. P_NOQTY deactivates the file-vs-SAP quantity check (3.5); the
*&   other checks, the allocation and the reconciliation stay active.
*&
*& Transfer mode (v1.0) - selection screen block B7, both options:
*&   - 1 Unrestricted stock (P_XUNR, default): one 301, as before.
*&   - 2 Blocked stock (P_XBLK): 343 in the source plant (blocked ->
*&     unrestricted), 301 (valuation type from the file), 344 in the
*&     target plant (unrestricted -> blocked).
*&   - 3 Quality inspection stock without inspection lot (P_XQI): 321 in
*&     the source plant, 301, 322 in the target plant (back to quality
*&     inspection). Only the QI quantity not held by an open inspection
*&     lot (QALS-LMENGEZUB, stock-relevant lots) is moved; the lot stock
*&     stays in the source plant.
*&   Modes 2 / 3: one material document per step, committed one after the
*&   other. 301 failed -> the first movement is reversed (344 / 322 in the
*&   source plant). Last movement failed -> status W, the stock is
*&   unrestricted in the target plant and the log says which movement to
*&   post. Simulation checks the first movement only (the 301 needs the
*&   stock to be unrestricted). The quantity check and the reconciliation
*&   then compare the file with the stock being moved (block B6 ignored).
*&
*& Detailed log (v1.1):
*&   - one ZPTP_MOV_EXEC row per movement and storage location in modes
*&     2 / 3 (BWART 343 / 321, 301, 344 / 322, reversal), each with its own
*&     material document;
*&   - one run-parameter row per run (ZPTP_SPLIT_VAL 054): option, transfer
*&     mode, stock scope, quantity check on / off, P_ZBAT, run mode;
*&   - mode 3: one row per material / batch / storage location whose QI
*&     stock is partly held by open inspection lots (ZPTP_SPLIT_VAL 055).
*&
*& Maximum number of materials (v1.4) - P_MAXMT, 0 = no limit: only
*&   the first P_MAXMT materials of the run (file order; option 2: stock
*&   order) are processed, the others are left for a next run. With a
*&   given RUN_ID, the lines already posted under that RUN_ID (301 rows
*&   in status S, real run) are skipped first, so that running again with
*&   the same RUN_ID takes the next materials. One W row (ZPTP_SPLIT_VAL
*&   056) gives what was processed and what is left.
*&
*& Background job (v1.5) - P_JOB: run from the screen with F8, the
*&   report submits itself with the same selection as a background job
*&   started immediately (job ZPTP_SPLIT_VAL_MIG), and shows the job
*&   number and the RUN_ID. The file must be on the application server.
*&   With P_CLR the logs are emptied in dialog first (confirmation), not
*&   again in the job. Result: spool of the job (SM37) and ZPTP_MOV_EXEC.
*&
*& SAP stock not in the file (v1.6, replaces the I / X reconciliation of
*&   3.2): a material + batch with stock in the source plant and no line
*&   in the file is transferred with the SAP stock of the transfer mode,
*&   with a warning in the message (ZPTP_SPLIT_VAL 010, type W). The
*&   valuation type is the one the file gives for the other batches of
*&   the same material (when they all agree), else the first valuation
*&   type of the material in the target plant; none when the material is
*&   not split-valuated there. Option 1, normal run (not on a
*&   reprocess-errors run), not with P_FONLY (v1.40: no longer tied to
*&   Full Validation Mode, which was removed).
*&   v1.38: for batch-managed materials the valuation type comes from
*&   the batch in the target plant or ZPTP_301_VALTYPE (see v1.38 below);
*&   the rule above stays for non-batch materials.
*&
*& Already transferred (v1.8): before posting, every line is looked up in
*&   ZPTP_MOV_EXEC for a real 301 already posted (status S, not a
*&   simulation) for the same material + batch and the same plant pair, in
*&   any earlier run. When found, the line is still processed, with a
*&   warning (ZPTP_SPLIT_VAL 057, type W) naming the latest RUN_ID, date
*&   and material document.
*&
*& Project stock (v1.9) - transfer mode 4 (P_XPRJ): the batches held in
*&   project stock (special stock Q, MSPR-PRLAB, unrestricted) in the
*&   source plant that match the selection screen (material, batch,
*&   material type) are transferred to the same WBS element in the target
*&   plant with one 301 Q per material + batch + WBS element (one item per
*&   storage location, mapped by ZPTP_SLOC_MAP). No input file: the
*&   quantities are the project stock, the valuation type is determined in
*&   the target plant (the material is not split-valuated in the source):
*&     - batch in the target plant with a valuation type: that one;
*&     - batch without valuation type: the valuation type of
*&       ZPTP_301_VALTYPE is set in the batch master (BAPI_BATCH_CHANGE);
*&     - no batch: the batch is created as in ZPTP_SPLIT_VAL_BATCH_COPY
*&       (F_EXTEND_BATCH: source batch attributes, classification not
*&       copied) with the valuation type of ZPTP_301_VALTYPE.
*&   ZPTP_301_VALTYPE: v1.38 rules below (until v1.37: active entries of
*&   the fiscal year of the posting date, most specific first: plant +
*&   material type, plant, material type, generic). A failing line is
*&   logged with status W and skipped (v1.38: status E when ZPTP_301_
*&   VALTYPE gives no single entry, 058 / 064); the next one is processed.
*&   P_SPLIT / P_NONSPL, P_NOVT, P_NOQTY and P_ZBAT do not apply.
*&
*& Valuation type of the batches without a file line (v1.38) - option 1
*&   (batches with stock of the transfer mode added by
*&   F_CHECK_SAP_NOT_IN_FILE) and mode 4 (project stock, no file). Every
*&   such batch has stock (> 0) in the source plant. Lines of the file
*&   keep their valuation type.
*&     - batch already in the target plant with a valuation type: that
*&       one, nothing is determined;
*&     - rule 1, material not split-valuated in the target plant: no
*&       valuation type (mode 4 too, until v1.37 it needed one);
*&     - rule 2, split-valuated: ZPTP_301_VALTYPE, active entry (ACTIVE
*&       = X) with WERKS = target plant and MTART = material type
*&       (F_DETERMINE_VALTYPE):
*&         1 reference fiscal year = fiscal year of the first posting
*&           date (BUDAT) of the batch in the source plant (MATDOC on
*&           MATBF, reversal movements and the movements they reversed
*&           left out: REVERSAL_MOVEMENT, CANCELLED);
*&         2 entry of the reference fiscal year;
*&         3 no movement, or no entry: entry of the fiscal year of the
*&           posting date P_BUDAT;
*&         4 several active entries for the fiscal year read: error 064
*&           (plant, material type, fiscal year), no fallback, the batch
*&           is not created;
*&         5 no entry in step 2 nor 3: error 058 (material, batch, both
*&           plants, material type, fiscal years tried), the batch is not
*&           created.
*&       The run goes on with the next line. The valuation type must
*&       exist in the target plant (MBEW, 003).
*&   Fiscal years: fiscal year variant of the company code of the target
*&   plant (T001W-BWKEY -> T001K-BUKRS -> T001-PERIV). Same rules as
*&   ZPTP_SPLIT_VAL_BATCH_COPY v1.9.
*&
*& No input file / stock back from 8Q01 to 8P01 (v1.39):
*&   - P_NOFIL "No input file" (block B5, option 2 only): no file is
*&     read, nothing is excluded. Every material with stock of the
*&     transfer mode in the source plant that matches the selection is
*&     transferred as in option 2 (checks 014 / 026 / 025, batch
*&     created in the target plant when missing, no valuation type).
*&     At least one of Material, Batch, Material type is required
*&     (Material * = every material on purpose); checked on the screen
*&     and again at START-OF-SELECTION, since a job scheduled directly
*&     does not pass the screen checks (F_CHECK_NOFILE). The file
*&     fields are display-only and their checks skipped (no file on
*&     the application server needed for a job). Online, background
*&     and background job alike; one run per transfer mode (1 - 3;
*&     mode 4 never reads a file).
*&   - Moving stock back: source plant 8Q01, target plant 8P01, option
*&     2 (with or without file) for materials not split-valuated in
*&     8P01. The plants are parameters; ZPTP_SLOC_MAP needs entries
*&     for the pair 8Q01 -> 8P01. The 301 carries no valuation type on
*&     the issuing side and none on the receiving side when the target
*&     plant is not split-valuated. A batch that already exists in the
*&     target plant is used as it is (not checked for a deletion flag).
*&
*& Valuation type check instead of Full / Direct mode (v1.40):
*&   The radio buttons P_FULL / P_DIR are replaced by the checkbox P_NOVT
*&   "Deactivate val. type check" (block B3, option 1, transfer modes
*&   1 - 3). It skips check 3.3 (003: the valuation type of the line
*&   exists in the target plant), for normal lines and for zero-stock
*&   batches (P_ZBAT); a material not split-valuated in the target plant
*&   is then posted without valuation type. The two other effects of the
*&   former Direct mode have their own checkboxes: P_NOQTY (no quantity
*&   check 3.5) and P_FONLY (no line added for SAP stock missing from
*&   the file). Former Direct mode = P_NOVT + P_NOQTY + P_FONLY (P_FONLY
*&   also leaves out, status X / 061, file lines not in the source
*&   plant). RUN_ID log field RUN_MODE: D = valuation type check
*&   deactivated, F = all checks.
*&
*& Direction (v1.41) - block B9, first on the screen:
*&   - Transfer mode (P_FWD, default): the migration exactly as before.
*&   - Backward mode (P_BWD): stock back from 8Q01 to 8P01. Clicking it
*&     proposes source plant 8Q01 and target plant 8P01 (editable),
*&     and sets option 2 (Non split valuation materials) with "No input
*&     file", both display-only while Backward mode is selected; the
*&     rules of v1.39 apply (Material / Batch / Material type required).
*&     "Deactivate val. type check", "Deactivate qty check vs file",
*&     "Only file items in src plant" and "Force qty to source stock"
*&     (option 1 only) are cleared and display-only too.
*&     Clicking Transfer mode again restores 8P01 -> 8Q01, option 1 and
*&     a file (F_DIRECTION_SWITCH, PAI of USER-COMMAND DIR). Backward
*&     mode with another option or with a file (variant, job scheduled
*&     directly) is refused (F_CHECK_DIRECTION). Stock types 1 - 3 and
*&     project stock (4) alike. List header and run-parameter row (054)
*&     show BACKWARD.
*&
*& Batch number of the file (v1.10): a numeric batch is normalised with
*&   leading zeros to 10 characters (123 -> 0000000123) and matched
*&   first in that form against the batches of the source plant (MCHA);
*&   when it does not exist there, the batch without leading zeros is
*&   tried. The batch found replaces the file value for every later
*&   step (stock, reconciliation, batch creation, posting, logs). When
*&   neither exists the normalised batch is kept. Non-numeric batches
*&   are compared as written (upper case). F_RESOLVE_BATCH.
*&
*& Batch with "," or "." (v1.35): a file batch holding a comma or a full
*&   stop is looked up in the source plant (MCHA: material + plant +
*&   batch) as written first; when it does not exist, with every "," and
*&   "." swapped (24.105 -> 24,105). The original wins when both exist,
*&   with a W row (ZPTP_SPLIT_VAL 063, possible duplicate batches). A
*&   match by the swapped value is used for every later step and logged:
*&   CHARG = SAP batch, CHARG_FILE = batch of the file, PUNCT_SUB = 'X'
*&   (ZPTP_MOV_EXEC, ALV columns File batch / Punct. swapped). Neither
*&   exists: the line fails (ZPTP_SPLIT_VAL 062, both values in the
*&   message). Other batches: leading-zero rule of v1.10 unchanged. The
*&   file itself is never changed. F_RESOLVE_BATCH.
*&
*& File name check (v1.11): the name of the input file (path excluded,
*&   case-insensitive) must match the stock type transferred:
*&     1 unrestricted -> contains UNRESTRICTED;
*&     2 blocked      -> contains BLOCK;
*&     3 QI w/o lot   -> contains QI and not QI_LOT.
*&   Checked on execution and again when the file is read (background
*&   job). P_NOFNM (Run control, blank by default) deactivates it. Mode 4
*&   reads no file and is not concerned.
*&
*& Forced quantity (v1.12): P_FQTY (Run control, blank by default),
*&   option 1, transfer modes 1 - 3. The quantity of each file line is
*&   replaced by the whole stock of its material + batch that the
*&   transfer mode moves in the source plant (unrestricted, blocked, or QI
*&   without inspection lot), whatever the file says. Several lines for
*&   one material + batch: the first line with a quantity (else the first
*&   line) carries the stock, the others are set to 0. No stock in the
*&   source plant -> quantity 0, status Z (P_ZBAT applies). The file
*&   quantity stays in QTY_INPUT; a line whose quantity changes carries a
*&   warning (ZPTP_SPLIT_VAL 060). The quantity check (3.5) then compares
*&   the forced quantities and passes. Option 2 and mode 4 already move
*&   the whole stock and ignore it. F_FORCE_QTY.
*&
*& Only file items (v1.33): P_FONLY (Run control, blank by default),
*&   option 1 only. Only the materials + batches of the file that exist
*&   in the source plant are treated:
*&     - a file line whose material is not extended to the source plant,
*&       or whose batch does not exist there (MCHA), is left out with
*&       status X (ZPTP_SPLIT_VAL 061) - not an error;
*&     - SAP stock not in the file is NOT added (F_CHECK_SAP_NOT_IN_FILE
*&       skipped: no 010 / 011 rows).
*&   Blank: as before. Option 2 and mode 4 ignore it. F_KEEP_FILE_ITEMS.
*&
*& Execution mode (v1.13; v1.15: own block B8, first on the screen,
*&   Online above Background; v1.25: P_JOB moved to B8, below them;
*&   v1.26: P_TEST moved to B8, last; v1.29: P_TEST hidden and ignored
*&   in Online mode, which always posts for real after its confirmation;
*&   v1.34: P_NOLOG "Simulation without log", ticked by default, below
*&   P_TEST: a simulation writes nothing to ZPTP_MOV_EXEC / ZPTP_BATCH_EXT,
*&   the result is in the ALV (spool in a job) only; no sequence is used.
*&   Input only with P_TEST ticked, hidden in Online mode; v1.37: P_TEST
*&   and P_NOLOG are no longer hidden in Online mode, only display-only):
*&   - Background (P_BGD, default): every line is processed in one run,
*&     exactly as before (in dialog, or as a job with P_JOB).
*&   - Online (P_ONL, dialog only): the file is read and checked as in
*&     background mode, but nothing is posted. The ALV lists one row per
*&     line, status R (ready); lines that cannot be posted (rejected by
*&     a file check, zero quantity without P_ZBAT) are logged at once as
*&     in background mode. The user ticks ONE line and presses "Post"
*&     (GUI status ZMIG_ALV, SE41: copy of SAPLKKBL STANDARD_FULLSCREEN
*&     + function POST): after a confirmation the line goes through all
*&     the checks and the posting of background mode (F_PROCESS_LINE /
*&     F_PROCESS_PRJ_LINE), is logged in ZPTP_MOV_EXEC under the same
*&     RUN_ID / sequence, and its row is replaced by the result rows. A
*&     line that failed can be posted again; a posted (or simulated)
*&     line cannot. P_TEST applies: Post then simulates. All options and
*&     transfer modes 1 - 4.
*&   v1.14: a double-click on a row ticks every row of that material and
*&     unticks the others (a second double-click on a material already
*&     fully ticked unticks it).
*&   v1.16: Post takes every ticked line that is ready or failed (one
*&     confirmation), posts them one after the other in file order,
*&     each exactly as a single line, and shows a summary; ticked lines
*&     already posted / simulated or with nothing to post are skipped.
*&
*& SAP variance (v1.17, v1.22), ALV only: SAP stock - quantity the run
*&   transfers, per material + batch (+ WBS element in mode 4). SAP
*&   stock = stock of the type moved in the source plant, all storage
*&   locations, read at the start of the run (GT_STOCK-MFREE; mode 4
*&   GT_PRJ_LOC). Quantity transferred = sum of the lines that can be
*&   posted (GT_INPUT_RAW, not rejected): file quantity, forced to the
*&   source stock (P_FQTY), or whole stock (option 2, mode 4); posted,
*&   simulated or still to post alike. 0 = the run takes the whole
*&   stock; > 0 = stock left in the source plant; < 0 = more to transfer
*&   than the stock. F_ALV_DECORATE.
*&
*& ALV colours (v1.18): rows alternate between two light colours at each
*&   change of material, in the order shown (F_ALV_BANDS). The status
*&   colour (red E / A / I, yellow W, green S / T) moved from the whole
*&   row to the cells Status, Msg Type and Message (GTY_OUT-CELLCOL).
*&   v1.23: green (S / T) and yellow (W) colour the whole row again, over
*&   the material band; red (E / A / I) stays on the three cells.
*&   v1.24: red colours the whole row too; the material band shows only
*&   on rows without a status colour (R, run rows without status).
*&   v1.19: a negative SAP variance (more to transfer than the SAP stock)
*&   is shown in a red cell.
*&   v1.20: and a warning is added at the end of the message (ALV only,
*&   rebuilt at every recalculation, not written to ZPTP_MOV_EXEC).
*&   v1.27: a SAP variance of 0 or more is shown in a green cell.
*&   v1.30: P_SVPOS (Run control, blank by default) shows only the rows
*&   whose SAP variance is 0 or more (display filter, like S_STAT; in
*&   Online mode the hidden lines cannot be posted).
*&   v1.28: a row posted or simulated (status S / T) is green with its
*&   success message: the warning of the line (010, 057, 060) is no
*&   longer put in front of it nor turns it into message type W; it is
*&   kept on the other rows (errors, zero quantity, ready to post).
*&
*& Batch management flag (v1.21): XCHPF (ALV BatchMgd, ZPTP_MOV_EXEC) is
*&   set on every row of a batch-managed material from the material
*&   master (source plant, else target plant), not only on the rows that
*&   found SAP stock. F_FILL_XCHPF, called by F_ADD_LOG and
*&   F_ALV_DECORATE.
*&
*& Execution strategies (sec.5), v1.40: every check runs by default; the
*&   checkboxes of block B3 deactivate one each: P_NOVT valuation type
*&   (3.3), P_NOQTY quantity (3.5), P_NOFNM file name; P_FONLY adds no
*&   line for SAP stock missing from the file (3.2). Until v1.39: Full
*&   Validation Mode / Direct Transfer Mode (all of 3.2, 3.3, 3.5 off).
*& Simulation (sec.7): P_TEST = 'X' (TESTRUN) - no movement, full logging.
*& RUN_ID / restart (sec.6): each run = RUN_ID + incremental sequence
*&   (001,002,...). A restart can target error-only lines.
*& Maintenance (sec.5): P_DEL deletes a RUN_ID from the Z tables only.
*&
*&---------------------------------------------------------------------*
*& Context
*&---------------------------------------------------------------------*
*& One-off migration report, run in simulation first, then for real, by
*& the migration team. Logs: ZPTP_MOV_EXEC (one row per record and
*& issuing storage location), ZPTP_BATCH_EXT (batch extensions). Postings
*& through BAPI_GOODSMVT_CREATE (GM code 04), batches through
*& BAPI_BATCH_CREATE.
*&
*&---------------------------------------------------------------------*
*& Assumptions
*&---------------------------------------------------------------------*
*& - Valuation level = plant (MBEW-BWKEY = target plant).
*& - Every issuing storage location holding stock has an entry in
*&   ZPTP_SLOC_MAP for the source / target plant pair.
*& - File quantities are in the material base unit.
*& - One valuation type per batch.
*&
*&---------------------------------------------------------------------*
*& Design decisions
*&---------------------------------------------------------------------*
*& - Storage-location allocation largest-first (pro rata to be confirmed).
*& - Logs committed in the same LUW as each posting.
*& - Allocation, the storage-location mapping and the target
*&   storage-location check run before batch creation, so no batch is
*&   created for a line that cannot be posted.
*& - No mapping entry blocks the line (024): there is no fallback to the
*&   same storage-location code.
*&
*&---------------------------------------------------------------------*
*& Related developments
*&---------------------------------------------------------------------*
*& DDIC objects and message class: ZPTP_SPLIT_VAL_DDIC.txt.
*&
*&---------------------------------------------------------------------*
REPORT zptp_split_val_mig LINE-SIZE 200.

TYPE-POOLS: abap, slis.

*&---------------------------------------------------------------------*
*&  Constants
*&---------------------------------------------------------------------*
CONSTANTS:
  gc_mov_type   TYPE bwart      VALUE '301',
  gc_gm_code    TYPE bapi2017_gm_code-gm_code VALUE '04',   " MB1B transfer
  gc_xchpf      TYPE marc-xchpf VALUE 'X',
  gc_msgid      TYPE symsgid    VALUE 'ZPTP_SPLIT_VAL',
* run mode
  gc_mode_full  TYPE c VALUE 'F',
  gc_mode_dir   TYPE c VALUE 'D',
* status codes (domain ZLOT_STATUS)
  gc_st_ok      TYPE c VALUE 'S',   " success / posted
  gc_st_err     TYPE c VALUE 'E',   " error / blocked / excluded
  gc_st_warn    TYPE c VALUE 'W',
  gc_st_test    TYPE c VALUE 'T',   " simulation, not posted
  gc_st_zero    TYPE c VALUE 'Z',   " zero quantity - no movement
  gc_st_skip    TYPE c VALUE 'X',   " skipped (reconciliation)
  gc_st_incons  TYPE c VALUE 'I',   " inconsistent (SAP not in file)
* transfer mode                                              [v1.0]
  gc_xfer_unr   TYPE c VALUE '1',   " unrestricted: 301
  gc_xfer_blk   TYPE c VALUE '2',   " blocked: 343 / 301 / 344
  gc_xfer_qi    TYPE c VALUE '3',   " quality inspection: 321 / 301 / 322
  gc_xfer_prj   TYPE c VALUE '4',   " project stock: 301 Q            [v1.9]
  gc_sobkz_prj  TYPE sobkz VALUE 'Q',  " special stock: project       [v1.9]
  gc_mdoc       TYPE c LENGTH 4 VALUE 'MDOC', " MATDOC-RECORD_TYPE, material document item [v1.38]
* plants proposed by the direction (block B9)                [v1.41]
  gc_werks_old  TYPE werks_d VALUE '8P01',   " source plant of the migration
  gc_werks_new  TYPE werks_d VALUE '8Q01'.   " new split-valuation plant

* online mode                                                  [v1.13]
CONSTANTS:
  gc_st_ready   TYPE c VALUE 'R',          " line ready to post, ALV only
  gc_status     TYPE sy-pfkey VALUE 'ZMIG_ALV',  " GUI status of the online ALV (SE41)
  gc_post       TYPE sy-ucomm VALUE 'POST',      " its function code
  gc_dclick     TYPE sy-ucomm VALUE '&IC1',      " ALV double-click [v1.14]
* state of a line in online mode
  gc_ln_ready   TYPE c VALUE 'R',          " not posted yet
  gc_ln_failed  TYPE c VALUE 'F',          " posting failed, can be posted again
  gc_ln_done    TYPE c VALUE 'D',          " posted or simulated
  gc_ln_none    TYPE c VALUE 'N'.          " nothing to post (rejected, zero quantity)

CONSTANTS:
* storage-location pool: consume / give back
  gc_take       TYPE i VALUE -1,
  gc_back       TYPE i VALUE 1.

* Placeholder values accepted in the batch column of the input file and
* reduced to blank. The requirement is a blank batch on a
* non-batch-managed material; these tokens are tolerated because the
* extracts produced outside SAP commonly carry one of them. Extend the
* list here if HBM delivers another convention.
* Declared value of the batch column stating that the material is not
* batch-managed, neither in the source plant nor in the target plant.
* The program verifies the declaration against the material master and
* posts the 301 with the valuation type only, without any batch.
CONSTANTS:
  gc_no_batch    TYPE string VALUE 'NO_BATCH,NOBATCH,NO-BATCH,NO BATCH'.

* Other values tolerated in the batch column and reduced to blank. These
* are deviations from the convention, not declarations: they raise the
* ZPTP_SPLIT_VAL 012 warning.
CONSTANTS:
  gc_dummy_batch TYPE string VALUE 'N/A,NA,NONE,NULL,-,--,#,.'.

*&---------------------------------------------------------------------*
*&  Types
*&---------------------------------------------------------------------*
* input file raw record (one physical line)
TYPES: BEGIN OF gty_input_raw,
         matnr TYPE matnr,
         charg TYPE charg_d,
         bwtar TYPE bwtar_d,
         menge TYPE menge_d,
         meins TYPE meins,
         norm  TYPE abap_bool,   " batch value was normalised to blank
         nobat TYPE abap_bool,   " line declares NO_BATCH
         bad   TYPE abap_bool,   " declaration refused, line blocked
         badno TYPE symsgno,     " message number of the refusal
         badtx TYPE bapi_msg,    " message text of the refusal
         auto  TYPE abap_bool,   " added from SAP stock, not in the file [v1.6]
         warn  TYPE bapi_msg,    " warning shown on its rows [v1.6]
         warnno TYPE symsgno,    " message number of the warning [v1.8]
         pspnr TYPE ps_psp_pnr,  " WBS element, project stock (mode 4) [v1.9]
         frc   TYPE abap_bool,   " quantity forced from the source plant [v1.12]
         charg_file TYPE charg_d, " batch as in the file, before matching [v1.35]
         punct TYPE abap_bool,   " matched with "," / "." swapped [v1.35]
         mfile TYPE menge_d,     " quantity of the file before forcing [v1.12]
       END OF gty_input_raw.
TYPES: gtt_input_raw TYPE STANDARD TABLE OF gty_input_raw WITH DEFAULT KEY.

* input file aggregated per MATNR + CHARG (for quantity validation)
TYPES: BEGIN OF gty_input_sum,
         matnr TYPE matnr,
         charg TYPE charg_d,
         menge TYPE menge_d,
         meins TYPE meins,
       END OF gty_input_sum.
TYPES: gtt_input_sum TYPE SORTED TABLE OF gty_input_sum
                    WITH UNIQUE KEY matnr charg.

* material master buffer: batch-management flag and base unit
TYPES: BEGIN OF gty_marc,
         matnr    TYPE matnr,
         werks    TYPE werks_d,
         mtart    TYPE mtart,      " MARA-MTART, material type
         xchpf    TYPE xchpf,      " MARC-XCHPF, plant level
         xchpf_cl TYPE xchpf,      " MARA-XCHPF, client level
         meins    TYPE meins,
         batchmgd TYPE abap_bool,  " derived: batch-managed in that plant
       END OF gty_marc.
TYPES: gtt_marc TYPE SORTED TABLE OF gty_marc WITH UNIQUE KEY matnr werks.

* materials whose NO_BATCH declaration was refused: their stock must not
* be reported a second time by the reconciliation
TYPES: gtt_matnr TYPE SORTED TABLE OF matnr WITH UNIQUE KEY table_line.

* Material + Batch keys blocked by a line-level check (unit of measure,
* several valuation types for one batch): their stock must not be
* reported again by the reconciliation                         [v0.3-16]
TYPES: BEGIN OF gty_badkey,
         matnr TYPE matnr,
         charg TYPE charg_d,
       END OF gty_badkey.
TYPES: gtt_badkey TYPE SORTED TABLE OF gty_badkey WITH UNIQUE KEY matnr charg.

* valuation segments of the target plant, buffered once       [v0.3-25]
TYPES: BEGIN OF gty_mbew,
         matnr TYPE matnr,
         bwtar TYPE bwtar_d,
         bwtty TYPE bwtty_d,      " valuation category (header row)
       END OF gty_mbew.
TYPES: gtt_mbew TYPE SORTED TABLE OF gty_mbew WITH UNIQUE KEY matnr bwtar.

* SAP unrestricted stock per MATNR + CHARG (+ batch-mgmt flag), all LGORT
TYPES: BEGIN OF gty_stock,
         matnr TYPE matnr,
         charg TYPE charg_d,
         werks TYPE werks_d,
         xchpf TYPE xchpf,
         menge TYPE menge_d,      " stock of the selected scope [v0.9]
         mfree TYPE menge_d,      " stock of the transfer mode: what is moved [v0.9, v1.0]
         meins TYPE meins,
       END OF gty_stock.
TYPES: gtt_stock TYPE SORTED TABLE OF gty_stock
               WITH UNIQUE KEY matnr charg.

* SAP unrestricted stock per MATNR + CHARG + LGORT (issuing side)
TYPES: BEGIN OF gty_stock_loc,
         matnr TYPE matnr,
         charg TYPE charg_d,
         lgort TYPE lgort_d,
         menge TYPE menge_d,      " stock read
         remng TYPE menge_d,      " remaining, not yet allocated in this run
         meins TYPE meins,
       END OF gty_stock_loc.
TYPES: gtt_stock_loc TYPE SORTED TABLE OF gty_stock_loc
                    WITH UNIQUE KEY matnr charg lgort.

* allocation of one input line over the issuing storage locations
TYPES: BEGIN OF gty_alloc,
         lgort     TYPE lgort_d,
         menge     TYPE menge_d,
         lgort_dst TYPE lgort_d,  " receiving location from ZPTP_SLOC_MAP [v0.6]
       END OF gty_alloc.
TYPES: gtt_alloc TYPE STANDARD TABLE OF gty_alloc WITH DEFAULT KEY.

* previous-run error keys (for restart of error lines)
TYPES: BEGIN OF gty_errkey,
         matnr TYPE matnr,
         charg TYPE charg_d,
         bwtar TYPE bwtar_d,
       END OF gty_errkey.
TYPES: gtt_errkey TYPE SORTED TABLE OF gty_errkey
                WITH UNIQUE KEY matnr charg bwtar.

* memorised batch-extension result for the run
TYPES: BEGIN OF gty_done,
         matnr TYPE matnr,
         charg TYPE charg_d,
         ok    TYPE abap_bool,
         msg   TYPE bapi_msg,
         id    TYPE symsgid,
         no    TYPE symsgno,
         ty    TYPE symsgty,
       END OF gty_done.
TYPES: gtt_done TYPE SORTED TABLE OF gty_done WITH UNIQUE KEY matnr charg.

* ALV / output row - mirrors ZPTP_MOV_EXEC
TYPES: BEGIN OF gty_out,
         run_id     TYPE zdelot_run_id,
         run_seq    TYPE numc3,
         run_mode   TYPE c,
         testrun    TYPE abap_bool,
         matnr      TYPE matnr,
         charg      TYPE charg_d,
         xchpf      TYPE xchpf,
         bwtar      TYPE bwtar_d,
         werks_src  TYPE werks_d,
         werks_dst  TYPE werks_d,
         lgort_src  TYPE lgort_d,
         lgort_dst  TYPE lgort_d,
         bwart      TYPE bwart,       " movement type of the row (blank = 301) [v1.1]
         menge_post TYPE menge_d,     " quantity of this posting line
         qty_input  TYPE menge_d,     " quantity of the input file line
         qty_sap    TYPE menge_d,
         variance   TYPE menge_d,
         sap_var    TYPE menge_d,     " SAP stock - quantity posted, ALV only [v1.17]
         meins      TYPE meins,
         status     TYPE c,
         mblnr      TYPE mblnr,
         mjahr      TYPE mjahr,
         msgty      TYPE symsgty,
         msgid      TYPE symsgid,
         msgno      TYPE symsgno,
         message    TYPE bapi_msg,
         normbat    TYPE abap_bool,   " batch value normalised to blank
         autowarn   TYPE bapi_msg,    " warning of the line (added from SAP stock, already transferred) [v1.6]
         autono     TYPE symsgno,     " its message number [v1.8]
         posid      TYPE ps_posid,    " WBS element, project stock (mode 4), ALV only [v1.9]
         line_id    TYPE i,           " input line (GT_INPUT_RAW index), 0 = run row, ALV only [v1.13]
         charg_file TYPE charg_d,     " batch as in the file (ZPTP_MOV_EXEC-CHARG_FILE) [v1.35]
         punct_sub  TYPE abap_bool,   " "," / "." swapped to match (ZPTP_MOV_EXEC-PUNCT_SUB) [v1.35]
         sel        TYPE c LENGTH 1,  " selection box of the online ALV [v1.13]
         sort_key   TYPE c LENGTH 1,  " display order of the status, ALV only
         rowcolor   TYPE c LENGTH 4,  " ALV row colour: material band, ALV only [v1.18]
         cellcol    TYPE slis_t_specialcol_alv,  " status colour of some cells, ALV only [v1.18]
       END OF gty_out.
TYPES: gtt_out TYPE STANDARD TABLE OF gty_out WITH DEFAULT KEY.

* result of one movement of transfer modes 2 / 3, logged as its own rows
*                                                              [v1.1]
TYPES: BEGIN OF gty_step,
         bwart   TYPE bwart,
         status  TYPE c LENGTH 1,
         mblnr   TYPE mblnr,
         mjahr   TYPE mjahr,
         msgid   TYPE symsgid,
         msgno   TYPE symsgno,
         msgty   TYPE symsgty,
         message TYPE bapi_msg,
       END OF gty_step.
TYPES: gtt_step TYPE STANDARD TABLE OF gty_step WITH DEFAULT KEY.

*&---------------------------------------------------------------------*
*&  Local helper class (valuation-segment existence check)
*&  Assumption: valuation level = plant, so BWKEY = target plant.
*&  Without BWTAR -> "any valuation-type segment exists for the material".
*&---------------------------------------------------------------------*
CLASS lcl_help DEFINITION.
  PUBLIC SECTION.
    CLASS-METHODS is_segment_created
      IMPORTING iv_matnr TYPE matnr
                iv_bwkey TYPE bwkey
                iv_bwtar TYPE bwtar_d OPTIONAL
      RETURNING VALUE(rv_exists) TYPE abap_bool.
*   True when the batch column holds a placeholder (see GC_DUMMY_BATCH)
*   rather than a real batch number.
    CLASS-METHODS is_dummy_batch
      IMPORTING iv_charg TYPE charg_d
      RETURNING VALUE(rv_dummy) TYPE abap_bool.
*   True when the batch column carries the NO_BATCH declaration.
    CLASS-METHODS is_no_batch
      IMPORTING iv_charg TYPE charg_d
      RETURNING VALUE(rv_no) TYPE abap_bool.
*   Numeric batch completed with leading zeros to 10 characters;
*   any other value unchanged                                [v1.10]
    CLASS-METHODS norm_batch
      IMPORTING iv_charg TYPE charg_d
      RETURNING VALUE(rv_charg) TYPE charg_d.
*   Numeric batch without its leading zeros; a batch of zeros only or
*   a non-numeric value unchanged                            [v1.10]
    CLASS-METHODS strip_batch
      IMPORTING iv_charg TYPE charg_d
      RETURNING VALUE(rv_charg) TYPE charg_d.
*   Batch with every "," replaced by "." and every "." by ","  [v1.35]
    CLASS-METHODS swap_punct
      IMPORTING iv_charg TYPE charg_d
      RETURNING VALUE(rv_charg) TYPE charg_d.
*   Buffers the valuation segments of one valuation area   [v0.3-25]
    CLASS-METHODS load_mbew
      IMPORTING iv_bwkey TYPE bwkey
                it_matnr TYPE gtt_matnr.
*   True when the material is split-valuated in the valuation area,
*   i.e. its MBEW header row carries a valuation category   [v0.3-18]
    CLASS-METHODS is_split_valuated
      IMPORTING iv_matnr TYPE matnr
                iv_bwkey TYPE bwkey
      RETURNING VALUE(rv_split) TYPE abap_bool.
*   First valuation type (ascending) of the material in the valuation
*   area, blank when none                                   [v1.6]
    CLASS-METHODS first_bwtar
      IMPORTING iv_matnr TYPE matnr
                iv_bwkey TYPE bwkey
      RETURNING VALUE(rv_bwtar) TYPE bwtar_d.
  PRIVATE SECTION.
    CLASS-DATA: gt_mbew  TYPE gtt_mbew,
                gv_bwkey TYPE bwkey.
    CLASS-METHODS is_in_list
      IMPORTING iv_val TYPE charg_d
                iv_list TYPE string
      RETURNING VALUE(rv_hit) TYPE abap_bool.
ENDCLASS.

CLASS lcl_help IMPLEMENTATION.
  METHOD is_segment_created.
    DATA lv_x TYPE matnr.
*   buffered valuation area                                  [v0.3-25]
    IF gv_bwkey IS NOT INITIAL AND iv_bwkey = gv_bwkey.
      rv_exists = abap_false.
      IF iv_bwtar IS INITIAL.
        LOOP AT gt_mbew TRANSPORTING NO FIELDS
             WHERE matnr = iv_matnr AND bwtar <> space.
          rv_exists = abap_true.
          EXIT.
        ENDLOOP.
      ELSE.
        READ TABLE gt_mbew TRANSPORTING NO FIELDS
             WITH TABLE KEY matnr = iv_matnr bwtar = iv_bwtar.
        rv_exists = xsdbool( sy-subrc = 0 ).
      ENDIF.
      RETURN.
    ENDIF.
    IF iv_bwtar IS INITIAL.
      SELECT SINGLE matnr FROM mbew INTO lv_x
        WHERE matnr = iv_matnr
          AND bwkey = iv_bwkey
          AND bwtar <> space.
    ELSE.
      SELECT SINGLE matnr FROM mbew INTO lv_x
        WHERE matnr = iv_matnr
          AND bwkey = iv_bwkey
          AND bwtar = iv_bwtar.
    ENDIF.
    rv_exists = COND #( WHEN sy-subrc = 0 THEN abap_true ELSE abap_false ).
  ENDMETHOD.

  METHOD load_mbew.
    CLEAR gt_mbew.
    gv_bwkey = iv_bwkey.
    IF it_matnr IS INITIAL.
      RETURN.
    ENDIF.
    SELECT matnr, bwtar, bwtty
      INTO CORRESPONDING FIELDS OF TABLE @gt_mbew
      FROM mbew
      FOR ALL ENTRIES IN @it_matnr
      WHERE matnr = @it_matnr-table_line
        AND bwkey = @iv_bwkey.
  ENDMETHOD.

  METHOD is_split_valuated.
    DATA ls_mbew TYPE gty_mbew.
    IF gv_bwkey IS NOT INITIAL AND iv_bwkey = gv_bwkey.
      READ TABLE gt_mbew INTO ls_mbew
           WITH TABLE KEY matnr = iv_matnr bwtar = space.
      rv_split = xsdbool( sy-subrc = 0 AND ls_mbew-bwtty IS NOT INITIAL ).
      RETURN.
    ENDIF.
    SELECT SINGLE bwtty FROM mbew INTO @DATA(lv_bwtty)
      WHERE matnr = @iv_matnr
        AND bwkey = @iv_bwkey
        AND bwtar = @space.
    rv_split = xsdbool( sy-subrc = 0 AND lv_bwtty IS NOT INITIAL ).
  ENDMETHOD.

  METHOD first_bwtar.
    DATA ls_mbew TYPE gty_mbew.
    CLEAR rv_bwtar.
    IF gv_bwkey IS NOT INITIAL AND iv_bwkey = gv_bwkey.
*     GT_MBEW is sorted by material and valuation type
      LOOP AT gt_mbew INTO ls_mbew WHERE matnr = iv_matnr AND bwtar <> space.
        rv_bwtar = ls_mbew-bwtar.
        EXIT.
      ENDLOOP.
      RETURN.
    ENDIF.
    SELECT bwtar FROM mbew INTO TABLE @DATA(lt_bwtar)
      WHERE matnr = @iv_matnr
        AND bwkey = @iv_bwkey
        AND bwtar <> @space.
    SORT lt_bwtar BY bwtar.
    READ TABLE lt_bwtar INTO DATA(ls_bwtar) INDEX 1.
    IF sy-subrc = 0.
      rv_bwtar = ls_bwtar-bwtar.
    ENDIF.
  ENDMETHOD.

  METHOD is_in_list.
    DATA: lt_tok TYPE STANDARD TABLE OF string,
          lv_tok TYPE string,
          lv_val TYPE string.
    rv_hit = abap_false.
    IF iv_val IS INITIAL.
      RETURN.
    ENDIF.
    lv_val = iv_val.
    CONDENSE lv_val.
    TRANSLATE lv_val TO UPPER CASE.
    SPLIT iv_list AT ',' INTO TABLE lt_tok.
    LOOP AT lt_tok INTO lv_tok.
      CONDENSE lv_tok.
      IF lv_tok IS NOT INITIAL AND lv_val = lv_tok.
        rv_hit = abap_true.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD is_dummy_batch.
    rv_dummy = is_in_list( iv_val = iv_charg iv_list = gc_dummy_batch ).
  ENDMETHOD.

  METHOD is_no_batch.
    rv_no = is_in_list( iv_val = iv_charg iv_list = gc_no_batch ).
  ENDMETHOD.

  METHOD norm_batch.                                            " [v1.10]
    rv_charg = iv_charg.
    CONDENSE rv_charg NO-GAPS.
    IF rv_charg IS INITIAL OR rv_charg CN '0123456789 '.
      rv_charg = iv_charg.
      RETURN.
    ENDIF.
    SHIFT rv_charg RIGHT DELETING TRAILING space.
    OVERLAY rv_charg WITH '0000000000'.
  ENDMETHOD.

  METHOD swap_punct.                                            " [v1.35]
*   TRANSLATE ... USING ',..,': each "," becomes "." and each "." becomes
*   "," in one pass (the pairs are applied per character)
    rv_charg = iv_charg.
    TRANSLATE rv_charg USING ',..,'.
  ENDMETHOD.

  METHOD strip_batch.                                           " [v1.10]
    rv_charg = iv_charg.
    CONDENSE rv_charg NO-GAPS.
    IF rv_charg IS INITIAL OR rv_charg CN '0123456789 '.
      rv_charg = iv_charg.
      RETURN.
    ENDIF.
    SHIFT rv_charg LEFT DELETING LEADING '0'.
    IF rv_charg IS INITIAL.
      rv_charg = iv_charg.
    ENDIF.
  ENDMETHOD.
ENDCLASS.

*&---------------------------------------------------------------------*
*&  Global data
*&---------------------------------------------------------------------*
DATA: gt_input_raw TYPE gtt_input_raw,
      gt_input_sum TYPE gtt_input_sum,
      gt_marc      TYPE gtt_marc,
      gt_badmat    TYPE gtt_matnr,
      gt_badkey    TYPE gtt_badkey,
      gt_file_matnr TYPE gtt_matnr,             " materials carried by the file [v0.7]
      gt_stock     TYPE gtt_stock,
      gt_stock_loc TYPE gtt_stock_loc,
      gt_errkey    TYPE gtt_errkey,
      gt_out       TYPE gtt_out,
      gt_mov_log   TYPE STANDARD TABLE OF zptp_mov_exec,
      gt_ext_log   TYPE STANDARD TABLE OF zptp_batch_ext,
      gv_run_id    TYPE zdelot_run_id,
      gv_run_seq   TYPE numc3,
      gv_run_mode  TYPE c,
      gv_scope_txt TYPE string,                   " stock compared with the file = stock moved [v1.7]
      gv_xfer      TYPE c,                        " transfer mode [v1.0]
      gv_move_txt  TYPE string,                   " label of the stock moved [v1.0]
      gv_posnr     TYPE numc06,
      gv_job       TYPE abap_bool.                " run handed over to a job [v1.5]

* storage locations of the target plant (T001L), buffered once [v0.4-27]
DATA: gt_lgort_dst TYPE SORTED TABLE OF lgort_d WITH UNIQUE KEY table_line.

* storage-location mapping source -> target for the plant pair of the
* run (ZPTP_SLOC_MAP), buffered once                          [v0.6-41]
TYPES: BEGIN OF gty_sloc_map,
         lgort_src TYPE lgort_d,
         lgort_dst TYPE lgort_d,
       END OF gty_sloc_map.
DATA: gt_sloc_map TYPE SORTED TABLE OF gty_sloc_map WITH UNIQUE KEY lgort_src.

* open inspection lots holding QI stock, per material / batch /
* storage location (transfer mode 3)                          [v1.0]
TYPES: BEGIN OF gty_qilot,
         matnr TYPE matnr,
         charg TYPE charg_d,
         lgort TYPE lgort_d,
         menge TYPE menge_d,
       END OF gty_qilot.
DATA: gt_qilot TYPE SORTED TABLE OF gty_qilot WITH UNIQUE KEY matnr charg lgort.

* project stock of the source plant per material / batch / WBS element /
* storage location (transfer mode 4)                          [v1.9]
TYPES: BEGIN OF gty_prj_loc,
         matnr TYPE matnr,
         charg TYPE charg_d,
         pspnr TYPE ps_psp_pnr,
         lgort TYPE lgort_d,
         menge TYPE menge_d,
       END OF gty_prj_loc.
DATA: gt_prj_loc TYPE SORTED TABLE OF gty_prj_loc
                 WITH UNIQUE KEY matnr charg pspnr lgort.

* WBS element: internal number -> external key (PRPS-POSID)    [v1.9]
TYPES: BEGIN OF gty_wbs,
         pspnr TYPE ps_psp_pnr,
         posid TYPE ps_posid,
       END OF gty_wbs.
DATA: gt_wbs TYPE SORTED TABLE OF gty_wbs WITH UNIQUE KEY pspnr.

* valuation type of the batches not in the file (option 1) and of the
* project stock (mode 4): active ZPTP_301_VALTYPE entries of the target
* plant, every material type and fiscal year              [v1.9, v1.38]
TYPES: BEGIN OF gty_vtrule,
         mtart TYPE mtart,
         gjahr TYPE gjahr,
         bwtar TYPE bwtar_d,
       END OF gty_vtrule,
       BEGIN OF gty_first,               " first valid movement in the source plant
         matnr TYPE matnr,
         charg TYPE charg_d,
         budat TYPE budat,
       END OF gty_first,
       BEGIN OF gty_fy,                  " fiscal year of a date, buffer
         datum TYPE datum,
         gjahr TYPE gjahr,
       END OF gty_fy.
* not unique on MTART + GJAHR: several active entries are an error [v1.38]
DATA: gt_vtrule   TYPE SORTED TABLE OF gty_vtrule WITH NON-UNIQUE KEY mtart gjahr,
      gt_first    TYPE SORTED TABLE OF gty_first WITH UNIQUE KEY matnr charg,
      gt_fy       TYPE HASHED TABLE OF gty_fy WITH UNIQUE KEY datum,
      gv_periv    TYPE periv,            " fiscal year variant, company code of the target plant
      gv_gjahr_bud TYPE gjahr,           " fiscal year of the posting date P_BUDAT
      gv_vt_read  TYPE abap_bool.        " F_READ_VALTYPE_RULES done

* valuation type of a batch in the target plant, transfer mode 4, once
* per material + batch (former local type of F_PROCESS_PROJECT) [v1.13]
TYPES: BEGIN OF gty_prj_vt,
         matnr TYPE matnr,
         charg TYPE charg_d,
         bwtar TYPE bwtar_d,
         act   TYPE c LENGTH 1,     " blank: batch ok, C: set valuation type, N: create batch
         ok    TYPE abap_bool,
         id    TYPE symsgid,
         no    TYPE symsgno,
         msg   TYPE bapi_msg,
         info  TYPE bapi_msg,       " origin of the valuation type
       END OF gty_prj_vt.
DATA: gt_prj_vt TYPE SORTED TABLE OF gty_prj_vt WITH UNIQUE KEY matnr charg.

* batch-extension results of the run, per material + batch (global so
* that the online postings share them)                         [v1.13]
DATA: gt_done TYPE gtt_done.

* online mode: state of every input line                     [v1.13]
TYPES: BEGIN OF gty_line,
         id    TYPE i,              " GT_INPUT_RAW index
         state TYPE c LENGTH 1,     " GC_LN_*
       END OF gty_line.
DATA: gt_line     TYPE SORTED TABLE OF gty_line WITH UNIQUE KEY id,
      gv_cur_line TYPE i.           " line being processed, copied to GTY_OUT-LINE_ID

* reference fields for SELECT-OPTIONS (FOR needs a field, not a table)
DATA: gv_sel_matnr TYPE matnr,
      gv_sel_charg TYPE charg_d,
      gv_sel_mtart TYPE mtart,
      gv_sel_stat  TYPE c LENGTH 1.

*&---------------------------------------------------------------------*
*&  Selection screen
*&---------------------------------------------------------------------*
* direction, first on the screen: Transfer mode = the migration as
* before (8P01 -> 8Q01); Backward mode = stock back from 8Q01 to 8P01,
* option 2 without input file (F_DIRECTION_SWITCH)          [v1.41]
SELECTION-SCREEN BEGIN OF BLOCK b9 WITH FRAME TITLE TEXT-b09.
  PARAMETERS: p_fwd RADIOBUTTON GROUP dir DEFAULT 'X'            " Transfer mode
                    USER-COMMAND dir,                            " sets the proposals of the direction
              p_bwd RADIOBUTTON GROUP dir.                       " Backward mode
SELECTION-SCREEN END OF BLOCK b9.

* execution mode, own block, shown first: online, then background
*                                                       [v1.13, v1.15]
SELECTION-SCREEN BEGIN OF BLOCK b8 WITH FRAME TITLE TEXT-b08.
  PARAMETERS: p_onl   RADIOBUTTON GROUP exm                      " online: post line by line from the ALV
                      USER-COMMAND exm,                          " refreshes the screen (P_TEST) [v1.29]
              p_bgd   RADIOBUTTON GROUP exm DEFAULT 'X'.         " background: all lines, as before
  PARAMETERS: p_job   TYPE abap_bool AS CHECKBOX.                " run as a background job [v1.5, moved v1.25]
  PARAMETERS: p_test  TYPE abap_bool DEFAULT 'X' AS CHECKBOX     " TESTRUN (simulation) [v1.1, moved v1.26]
                      USER-COMMAND tst.                          " refreshes the screen (P_NOLOG) [v1.34]
  PARAMETERS: p_nolog TYPE abap_bool DEFAULT 'X' AS CHECKBOX.    " simulation without log [v1.34]
SELECTION-SCREEN END OF BLOCK b8.

* run control                                               [v1.1]
SELECTION-SCREEN BEGIN OF BLOCK b3 WITH FRAME TITLE TEXT-b03.
* v1.40: replaces Full Validation / Direct Transfer Mode (P_FULL / P_DIR)
  PARAMETERS: p_novt  TYPE abap_bool AS CHECKBOX.                " deactivate the valuation type check (003) [v1.40]
  PARAMETERS: p_noqty TYPE abap_bool AS CHECKBOX.                " deactivate the quantity check vs file [v0.9, moved v1.6]
  PARAMETERS: p_nofnm TYPE abap_bool AS CHECKBOX.                " deactivate the file name check [v1.11]
  PARAMETERS: p_fqty  TYPE abap_bool AS CHECKBOX.                " force quantity = source-plant stock [v1.12]
  PARAMETERS: p_svpos TYPE abap_bool AS CHECKBOX.                " ALV: only SAP variance >= 0 [v1.30]
  PARAMETERS: p_fonly TYPE abap_bool AS CHECKBOX.                " only file items in the source plant [v1.33]
  SELECT-OPTIONS: s_stat FOR gv_sel_stat.                        " ALV status filter, blank = all
* input file, as a sub-block of Run control                  [v1.7]
  SELECTION-SCREEN BEGIN OF BLOCK b2 WITH FRAME TITLE TEXT-b02.
    PARAMETERS: p_srv RADIOBUTTON GROUP src                        " app server
                      USER-COMMAND src,
                p_loc RADIOBUTTON GROUP src DEFAULT 'X'.           " local (GUI upload), default [v1.1]
    PARAMETERS: p_file TYPE string LOWER CASE,
                p_sep  TYPE c DEFAULT ';'.
  SELECTION-SCREEN END OF BLOCK b2.
* maintenance, as a sub-block of Run control                 [v1.7]
  SELECTION-SCREEN BEGIN OF BLOCK b4 WITH FRAME TITLE TEXT-b04.
    PARAMETERS: p_runid TYPE zdelot_run_id.                      " blank = new RUN_ID [moved v1.7]
    PARAMETERS: p_reprc TYPE abap_bool AS CHECKBOX.              " reprocess error lines only [moved v1.12]
    PARAMETERS: p_del TYPE abap_bool AS CHECKBOX,                  " delete RUN_ID (Z tables only)
                p_clr TYPE abap_bool AS CHECKBOX.                  " empty ALL log tables before the run
  SELECTION-SCREEN END OF BLOCK b4.
SELECTION-SCREEN END OF BLOCK b3.

* processing option                                          [v0.7]
SELECTION-SCREEN BEGIN OF BLOCK b5 WITH FRAME TITLE TEXT-b05.
  PARAMETERS: p_split  RADIOBUTTON GROUP opt DEFAULT 'X',        " 1 Split Valuation Materials
              p_nonspl RADIOBUTTON GROUP opt.                    " 2 Non split valuation materials
* option 2 without input file: nothing excluded, the selection
* (material / batch / material type) is mandatory           [v1.39]
  PARAMETERS: p_nofil  TYPE abap_bool AS CHECKBOX                " no input file (option 2)
                       USER-COMMAND nof.                         " refreshes the screen (file fields)
  PARAMETERS: p_zbat   TYPE abap_bool AS CHECKBOX.               " create batches with zero stock [v0.8]
SELECTION-SCREEN END OF BLOCK b5.

* stock type transferred                                    [v1.0]
SELECTION-SCREEN BEGIN OF BLOCK b7 WITH FRAME TITLE TEXT-b07.
  PARAMETERS: p_xunr RADIOBUTTON GROUP xfr DEFAULT 'X',          " 1 unrestricted: 301
              p_xblk RADIOBUTTON GROUP xfr,                      " 2 blocked: 343 / 301 / 344
              p_xqi  RADIOBUTTON GROUP xfr,                      " 3 QI without lot: 321 / 301 / 322
              p_xprj RADIOBUTTON GROUP xfr.                      " 4 project stock: 301 Q [v1.9]
SELECTION-SCREEN END OF BLOCK b7.

SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE TEXT-b01.
  PARAMETERS: p_wsrc TYPE werks_d OBLIGATORY DEFAULT '8P01',   " source plant
              p_wdst TYPE werks_d OBLIGATORY DEFAULT '8Q01'.    " target plant
  SELECT-OPTIONS: s_matnr FOR gv_sel_matnr,                     " optional filter
                  s_charg FOR gv_sel_charg,
                  s_mtart FOR gv_sel_mtart.                     " material type
  PARAMETERS: p_budat TYPE budat DEFAULT sy-datum.              " posting date (mandatory on execution)
  PARAMETERS: p_maxmt TYPE i DEFAULT 9999999.                    " max. materials per run, 0 = all [v1.4, moved v1.7]
SELECTION-SCREEN END OF BLOCK b1.

*&---------------------------------------------------------------------*
*&  F4 help for the input file path (local and application server)
*&---------------------------------------------------------------------*
AT SELECTION-SCREEN ON VALUE-REQUEST FOR p_file.
  PERFORM f_f4_file.

*&---------------------------------------------------------------------*
*&  F4 help for the status filter: values with meaning, several can be
*&  ticked
*&---------------------------------------------------------------------*
AT SELECTION-SCREEN ON VALUE-REQUEST FOR s_stat-low.
  PERFORM f_f4_status.
AT SELECTION-SCREEN ON VALUE-REQUEST FOR s_stat-high.
  PERFORM f_f4_status.

*&---------------------------------------------------------------------*
*&  Screen layout: Simulation is hidden in Online mode, which always
*&  posts for real                                              [v1.29]
*&---------------------------------------------------------------------*
AT SELECTION-SCREEN OUTPUT.
* Online mode: Simulation and Simulation without log stay visible but
* are display-only (they do not apply, Online always posts for real).
* Simulation without log is also display-only when Simulation is not
* ticked (a real run is always logged).                [v1.29, v1.37]
* SCREEN-INPUT is character-like: '0' / '1' as text literals   [v1.32]
  LOOP AT SCREEN.
    IF screen-name = 'P_TEST'.
      screen-input = COND #( WHEN p_onl = abap_true THEN '0' ELSE '1' ).
      MODIFY SCREEN.
    ELSEIF screen-name = 'P_NOLOG'.
      screen-input = COND #( WHEN p_onl = abap_true OR p_test = abap_false THEN '0' ELSE '1' ).
      MODIFY SCREEN.
*   Backward mode: option 2 without input file, fixed; the option 1
*   checkboxes it ignores are greyed out                        [v1.41]
    ELSEIF p_bwd = abap_true AND ( screen-name = 'P_SPLIT' OR screen-name = 'P_NONSPL'
                                OR screen-name = 'P_NOFIL' OR screen-name = 'P_NOVT'
                                OR screen-name = 'P_NOQTY' OR screen-name = 'P_FONLY'
                                OR screen-name = 'P_FQTY' ).
      screen-input = '0'.
      MODIFY SCREEN.
*   No input file: the file fields are display-only            [v1.39]
    ELSEIF p_nofil = abap_true AND ( screen-name = 'P_FILE' OR screen-name = 'P_SEP'
                                  OR screen-name = 'P_SRV'  OR screen-name = 'P_LOC'
                                  OR screen-name = 'P_NOFNM' ).
      screen-input = '0'.
      MODIFY SCREEN.
    ENDIF.
  ENDLOOP.

*&---------------------------------------------------------------------*
*&  Screen consistency                                        [v0.2 - 2]
*&---------------------------------------------------------------------*
AT SELECTION-SCREEN.
  PERFORM f_direction_switch.                                   " [v1.41]
  PERFORM f_check_screen.

*&---------------------------------------------------------------------*
*&  Main
*&---------------------------------------------------------------------*
START-OF-SELECTION.

  DATA lv_clr_ok TYPE abap_bool.

* Maintenance path: delete a RUN_ID from Z tables and stop.
  IF p_del = abap_true.
    PERFORM f_delete_run.
    RETURN.
  ENDIF.

* Also enforced here: a background job does not pass the screen
* checks of AT SELECTION-SCREEN.                             [v0.3-23]
  IF p_budat IS INITIAL.
    MESSAGE 'Posting date is required' TYPE 'E'.
  ENDIF.
* same for the No input file rules (job scheduled directly) [v1.39]
  PERFORM f_check_direction.                                    " [v1.41]
  PERFORM f_check_nofile.

* Option: empty all the log tables before the run
  IF p_clr = abap_true.
    PERFORM f_clear_logs CHANGING lv_clr_ok.
    IF lv_clr_ok = abap_false.
      RETURN.
    ENDIF.
  ENDIF.

* Option: run as a background job started immediately       [v1.5]
  IF p_job = abap_true AND sy-batch = abap_false.
    PERFORM f_submit_job.
    gv_job = abap_true.
    RETURN.
  ENDIF.

* Online mode needs a user in front of the ALV               [v1.13]
  IF p_onl = abap_true AND sy-batch = abap_true.
    MESSAGE 'Online mode cannot run in a background job - choose Background' TYPE 'E'.
  ENDIF.

* Online mode: Simulation does not apply, the postings are real
* (each one confirmed in the ALV); the value of a variant is ignored
*                                                              [v1.29]
  IF p_onl = abap_true.
    CLEAR p_test.
  ENDIF.

  PERFORM f_init.

* Transfer mode 4: project stock, no input file              [v1.9]
  IF gv_xfer = gc_xfer_prj.
    PERFORM f_prepare_project.
    PERFORM f_apply_max_materials.
    PERFORM f_check_already_posted.
    PERFORM f_process_project.
    PERFORM f_save_logs.

* Option 2: materials NOT in the file, no split valuation   [v0.7]
  ELSEIF p_nonspl = abap_true.
    PERFORM f_prepare_nonsplit.
    PERFORM f_apply_max_materials.                              " [v1.4]
    PERFORM f_check_already_posted.                             " [v1.8]
    PERFORM f_process_lines.
    PERFORM f_save_logs.
  ELSE.

* 3.1 - read stock and input file
  PERFORM f_read_input CHANGING gt_input_raw.
  IF gt_input_raw IS INITIAL.
    PERFORM f_save_logs.                     " keep the rejected lines
    MESSAGE 'No usable line in the input file - see the log for rejected lines' TYPE 'E'.
  ENDIF.
* Batch column normalisation must happen before the aggregation, since
* it changes the Material + Batch key of the file.              [v0.2-10]
  PERFORM f_read_marc.
  PERFORM f_filter_mtart.
  PERFORM f_validate_no_batch.
  PERFORM f_normalise_batch.
* batch number: normalised (leading zeros) first, then without [v1.10]
  PERFORM f_resolve_batch.
* unit of measure and one valuation type per batch       [v0.3-16, 19]
  PERFORM f_validate_lines.

* P_FONLY: file lines not in the source plant left out       [v1.33]
  PERFORM f_keep_file_items.

  PERFORM f_aggregate_input.
  PERFORM f_read_sap_stock.

* Restart of error lines only (sec.6)
  IF p_reprc = abap_true.
    PERFORM f_load_prev_errors.
  ENDIF.

* P_FQTY: quantities of the file replaced by the source-plant stock
*                                                              [v1.12]
  PERFORM f_force_qty.

* 3.2 - materials/batches in SAP but not in file (inconsistency check).
*       Skipped on a reprocess-errors-only run: the input set is then a
*       subset by construction and every untouched record would be
*       re-logged as I / X.                                   [v0.2 - 3]
* P_FONLY: only the items of the file, nothing added       [v1.33]
  IF p_reprc = abap_false AND p_fonly = abap_false.
    PERFORM f_check_sap_not_in_file.
  ENDIF.

* maximum number of materials of this run                    [v1.4]
  PERFORM f_apply_max_materials.

* warning for a material + batch already transferred         [v1.8]
  PERFORM f_check_already_posted.

* 3.2 - 3.6 - process every input line
  PERFORM f_process_lines.

* 4. - persist
  PERFORM f_save_logs.

  ENDIF.

END-OF-SELECTION.
* nothing to show when the run was handed over to a job        [v1.5]
  IF gv_job = abap_false.
    PERFORM f_display_alv.
  ENDIF.

*&---------------------------------------------------------------------*
*&      Form  F_F4_STATUS
*&      Value list of the status codes. The first value ticked goes in
*&      the field, the other ones are added to the selection table.
*&---------------------------------------------------------------------*
FORM f_f4_status.
* DDIC-typed value table (DD07V): the help function reads the field
* descriptions from the dictionary
  DATA: lt_val   TYPE STANDARD TABLE OF dd07v WITH DEFAULT KEY,
        lt_ret   TYPE STANDARD TABLE OF ddshretval,
        lt_dynp  TYPE STANDARD TABLE OF dynpread,
        ls_dynp  TYPE dynpread,
        lv_first TYPE abap_bool VALUE abap_true.

  lt_val = VALUE #( ( domvalue_l = gc_st_ok     ddtext = 'Success - posted' )
                    ( domvalue_l = gc_st_err    ddtext = 'Error - blocked or excluded' )
                    ( domvalue_l = gc_st_warn   ddtext = 'Warning' )
                    ( domvalue_l = gc_st_test   ddtext = 'Simulation OK - not posted' )
                    ( domvalue_l = gc_st_zero   ddtext = 'Zero quantity - no movement' )
                    ( domvalue_l = gc_st_skip   ddtext = 'Skipped (reconciliation)' )
                    ( domvalue_l = gc_st_incons ddtext = 'Inconsistent (SAP stock not in file)' )
                    ( domvalue_l = gc_st_ready  ddtext = 'Ready to post (online mode)' ) ).  " [v1.13]

  CALL FUNCTION 'F4IF_INT_TABLE_VALUE_REQUEST'
    EXPORTING  retfield        = 'DOMVALUE_L'
               window_title    = 'Status'
               value_org       = 'S'
               multiple_choice = abap_true
    TABLES     value_tab       = lt_val
               return_tab      = lt_ret
    EXCEPTIONS parameter_error = 1
               no_values_found = 2
               OTHERS          = 3.
  IF sy-subrc <> 0.
    MESSAGE |Status value help could not be displayed (return code { sy-subrc })|
            TYPE 'S' DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.
  IF lt_ret IS INITIAL.
    RETURN.
  ENDIF.

  LOOP AT lt_ret INTO DATA(ls_ret).
    IF lv_first = abap_true.
      lv_first = abap_false.
      ls_dynp-fieldname  = 'S_STAT-LOW'.
      ls_dynp-fieldvalue = ls_ret-fieldval.
      APPEND ls_dynp TO lt_dynp.
      CALL FUNCTION 'DYNP_VALUES_UPDATE'
        EXPORTING  dyname     = sy-repid
                   dynumb     = sy-dynnr
        TABLES     dynpfields = lt_dynp
        EXCEPTIONS OTHERS     = 1.
    ELSE.
      APPEND VALUE #( sign = 'I' option = 'EQ' low = ls_ret-fieldval ) TO s_stat.
    ENDIF.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_MOVE_QTY                                        [v1.0]
*&      Quantity of one MCHB / MARD row that the transfer mode moves; it
*&      is also the quantity compared with the file (v1.7). Mode 3 leaves
*&      out the QI quantity held by open inspection lots.
*&---------------------------------------------------------------------*
FORM f_move_qty USING    iv_matnr TYPE matnr
                         iv_charg TYPE charg_d
                         iv_lgort TYPE lgort_d
                         iv_unr   TYPE menge_d
                         iv_blk   TYPE menge_d
                         iv_qi    TYPE menge_d
                CHANGING cv_move  TYPE menge_d
                         cv_scope TYPE menge_d.
  DATA ls_lot TYPE gty_qilot.

  CASE gv_xfer.
    WHEN gc_xfer_blk.
      cv_move  = iv_blk.
      cv_scope = cv_move.
    WHEN gc_xfer_qi.
*     QI stock of this storage location held by open inspection lots
      cv_move = iv_qi.
      READ TABLE gt_qilot INTO ls_lot
           WITH TABLE KEY matnr = iv_matnr charg = iv_charg lgort = iv_lgort.
      IF sy-subrc = 0.
        cv_move = cv_move - ls_lot-menge.
      ENDIF.
      IF cv_move < 0.
        cv_move = 0.
      ENDIF.
      cv_scope = cv_move.
    WHEN OTHERS.
      cv_move  = iv_unr.
      cv_scope = cv_move.                                       " [v1.7]
  ENDCASE.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_LOG_LOT_LEFT                                    [v1.1]
*&      Transfer mode 3: QI stock of a material / batch / storage location
*&      held by open inspection lots stays in the source plant. Logged
*&      (ZPTP_SPLIT_VAL 055) for the materials the run deals with: in the
*&      file (option 1), or not in the file (option 2).
*&---------------------------------------------------------------------*
FORM f_log_lot_left USING iv_matnr TYPE matnr
                          iv_charg TYPE charg_d
                          iv_lgort TYPE lgort_d
                          iv_qty   TYPE menge_d
                          iv_meins TYPE meins
                          iv_xchpf TYPE xchpf.
  DATA ls_out TYPE gty_out.

  IF p_split = abap_true.
    READ TABLE gt_input_sum TRANSPORTING NO FIELDS
         WITH TABLE KEY matnr = iv_matnr charg = iv_charg.
    CHECK sy-subrc = 0.
  ELSE.
    READ TABLE gt_file_matnr TRANSPORTING NO FIELDS
         WITH TABLE KEY table_line = iv_matnr.
    CHECK sy-subrc <> 0.
  ENDIF.

  ls_out-matnr     = iv_matnr.
  ls_out-charg     = iv_charg.
  ls_out-xchpf     = iv_xchpf.
  ls_out-lgort_src = iv_lgort.
  ls_out-qty_sap   = iv_qty.
  ls_out-meins     = iv_meins.
  ls_out-bwart     = '321'.
  ls_out-status    = gc_st_warn.
  ls_out-message   = |{ iv_qty } { iv_meins } of QI stock held by open inspection lots | &&
                     |stays in plant { p_wsrc }, storage location { iv_lgort } - not moved|.
  PERFORM f_add_log USING gc_msgid '055' 'W' CHANGING ls_out.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_READ_QI_LOTS                                    [v1.0]
*&      QI stock still held by open, stock-relevant inspection lots of the
*&      source plant (QALS-LMENGEZUB = quantity still to be posted by the
*&      usage decision). This stock is not moved by transfer mode 3.
*&      Per material / batch / storage location (QALS-LAGORTCHRG).
*&      Assumption to verify: LMENGEZUB is in the base unit.
*&---------------------------------------------------------------------*
FORM f_read_qi_lots.
  DATA ls_lot TYPE gty_qilot.

  CLEAR gt_qilot.
  SELECT matnr, charg, lagortchrg, lmengezub
    FROM qals
    INTO TABLE @DATA(lt_qals)
    WHERE werk      =  @p_wsrc
      AND matnr     IN @s_matnr
      AND insmk     =  @abap_true
      AND lmengezub >  0.

  LOOP AT lt_qals INTO DATA(ls_qals).
    CLEAR ls_lot.
    ls_lot-matnr = ls_qals-matnr.
    ls_lot-charg = ls_qals-charg.
    ls_lot-lgort = ls_qals-lagortchrg.
    ls_lot-menge = ls_qals-lmengezub.
    COLLECT ls_lot INTO gt_qilot.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_F4_FILE                                         [v0.5-30]
*&      F4 help for the input file path (local and application server)
*&---------------------------------------------------------------------*
FORM f_f4_file.
* PC: Windows file dialog. Application server: list of the files of
* the directory typed in the field (DIR_HOME when none), F_F4_SERVER,
* as in ZPTP_SPLIT_VAL_BATCH_COPY.                             [v1.2]
  DATA: lt_ftab TYPE filetable,
        ls_ftab TYPE file_table,
        lv_rc   TYPE i,
        lv_usr  TYPE i,
        lt_dynp TYPE STANDARD TABLE OF dynpread.

* current values on the screen: the radio buttons and the path typed
* are not yet transferred to the program at F4 time
  lt_dynp = VALUE #( ( fieldname = 'P_SRV' ) ( fieldname = 'P_FILE' ) ).
  CALL FUNCTION 'DYNP_VALUES_READ'
    EXPORTING  dyname     = sy-repid
               dynumb     = sy-dynnr
    TABLES     dynpfields = lt_dynp
    EXCEPTIONS OTHERS     = 1.
  IF sy-subrc = 0.
    READ TABLE lt_dynp INTO DATA(ls_dynp) WITH KEY fieldname = 'P_SRV'.
    IF sy-subrc = 0.
      p_srv = ls_dynp-fieldvalue.
      p_loc = xsdbool( p_srv <> abap_true ).
    ENDIF.
    READ TABLE lt_dynp INTO ls_dynp WITH KEY fieldname = 'P_FILE'.
    IF sy-subrc = 0.
      p_file = condense( CONV string( ls_dynp-fieldvalue ) ).
    ENDIF.
  ENDIF.

  IF p_loc = abap_true.
    CALL METHOD cl_gui_frontend_services=>file_open_dialog
      EXPORTING window_title = 'Select HBM Valuation Type Input File'
      CHANGING  file_table   = lt_ftab
                rc           = lv_rc
                user_action  = lv_usr.
    IF lv_usr = cl_gui_frontend_services=>action_ok.
      READ TABLE lt_ftab INDEX 1 INTO ls_ftab.
      IF sy-subrc = 0.
        p_file = ls_ftab-filename.
      ENDIF.
    ENDIF.
  ELSE.
*   F4_DXFILENAME_TOPRECURSION failed on system directories such as
*   /usr ("IDoc internal error"): replaced by a plain file list [v1.2]
    PERFORM f_f4_server.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_F4_SERVER                                       [v1.2]
*&      Files of one application-server directory: the directory part of
*&      the path typed in P_FILE, or DIR_HOME when the field holds no
*&      directory. To go up or elsewhere, type that directory in the
*&      field and press F4 again. The chosen file fills P_FILE.
*&---------------------------------------------------------------------*
FORM f_f4_server.
  DATA: lv_path  TYPE string,
        lv_dir   TYPE eps2filnam,
        lv_sep   TYPE c,
        lv_value TYPE spfl_parameter_value,
        lt_list  TYPE STANDARD TABLE OF eps2fili,
        lt_ret   TYPE STANDARD TABLE OF ddshretval.

  lv_path = p_file.
  IF lv_path CA '/\'.
*   directory = everything before the last separator
    FIND ALL OCCURRENCES OF REGEX '[\\/]' IN lv_path MATCH OFFSET DATA(lv_off).
    lv_sep = lv_path+lv_off(1).
    IF lv_off = 0.
      lv_dir = lv_sep.                                  " root directory
    ELSE.
      lv_dir = substring( val = lv_path len = lv_off ).
    ENDIF.
  ELSE.
    cl_spfl_profile_parameter=>get_value( EXPORTING name  = 'DIR_HOME'
                                          IMPORTING value = lv_value ).
    lv_dir = lv_value.
    lv_sep = COND #( WHEN lv_dir CA '\' THEN '\' ELSE '/' ).
  ENDIF.
  IF lv_dir IS INITIAL.
    MESSAGE 'Type a directory in the file field, then press F4' TYPE 'S' DISPLAY LIKE 'W'.
    RETURN.
  ENDIF.

  CALL FUNCTION 'EPS2_GET_DIRECTORY_LISTING'
    EXPORTING  iv_dir_name            = lv_dir
    TABLES     dir_list               = lt_list
    EXCEPTIONS invalid_eps_subdir     = 1
               sapgparam_failed       = 2
               build_directory_failed = 3
               no_authorization       = 4
               read_directory_failed  = 5
               too_many_read_errors   = 6
               empty_directory_list   = 7
               OTHERS                 = 8.
  CASE sy-subrc.
    WHEN 0.
    WHEN 4.
      MESSAGE |No authorization to read directory { lv_dir } (S_DATASET)| TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    WHEN 7.
      MESSAGE |Directory { lv_dir } is empty| TYPE 'S' DISPLAY LIKE 'W'.
      RETURN.
    WHEN OTHERS.
      MESSAGE |Directory { lv_dir } cannot be read (return code { sy-subrc }) - check the path in AL11|
              TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
  ENDCASE.

  SORT lt_list BY name.
  CALL FUNCTION 'F4IF_INT_TABLE_VALUE_REQUEST'
    EXPORTING  retfield        = 'NAME'
               window_title    = CONV char40( |Files in { lv_dir }| )
               value_org       = 'S'
    TABLES     value_tab       = lt_list
               return_tab      = lt_ret
    EXCEPTIONS parameter_error = 1
               no_values_found = 2
               OTHERS          = 3.
  IF sy-subrc <> 0.
    RETURN.
  ENDIF.
  READ TABLE lt_ret INTO DATA(ls_ret) INDEX 1.
  IF sy-subrc = 0 AND ls_ret-fieldval IS NOT INITIAL.
    p_file = COND #( WHEN substring( val = CONV string( lv_dir ) off = strlen( lv_dir ) - 1 len = 1 ) = lv_sep
                     THEN |{ lv_dir }{ ls_ret-fieldval }|
                     ELSE |{ lv_dir }{ lv_sep }{ ls_ret-fieldval }| ).
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_CHECK_SCREEN                              [v0.2-2, v0.5-30]
*&      Selection-screen consistency, on execution only.
*&---------------------------------------------------------------------*
FORM f_check_screen.

* Checks run only when the report is executed (F8, background job,
* print), not on every user command such as the switch between server
* and local file.                                            [v0.3-23]
  CHECK sy-ucomm = 'ONLI' OR sy-ucomm = 'SJOB' OR sy-ucomm = 'PRIN'.

  IF p_del = abap_true.
*   maintenance path: only the RUN_ID is relevant
    IF p_runid IS INITIAL.
      MESSAGE 'RUN_ID is required for the delete/maintenance option' TYPE 'E'.
    ENDIF.
    RETURN.
  ENDIF.

* --- direction: Backward mode = option 2 without input file  [v1.41]
  PERFORM f_check_direction.

* --- background job: no PC file in a job                       [v1.5]
*     (transfer mode 4 reads no file                           [v1.9])
*     (option 2 without input file reads none either           [v1.39])
  IF p_job = abap_true AND p_loc = abap_true AND p_xprj = abap_false
     AND NOT ( p_nofil = abap_true AND p_nonspl = abap_true ).
    MESSAGE 'A background job needs the file on the application server - copy it first with ZPTP_SPLIT_VAL_UPLD'
            TYPE 'E'.
  ENDIF.

* --- online mode runs in dialog                               [v1.13]
  IF p_onl = abap_true AND p_job = abap_true.
    MESSAGE 'Online mode runs in dialog - untick "Run as background job" or choose Background'
            TYPE 'E'.
  ENDIF.

* --- maximum number of materials                              [v1.4]
  IF p_maxmt < 0.
    MESSAGE 'The maximum number of materials cannot be negative (0 = no limit)' TYPE 'E'.
  ENDIF.

* --- emptying the logs removes the history a reprocessing relies on
  IF p_clr = abap_true AND p_reprc = abap_true.
    MESSAGE 'Delete all logs cannot be combined with Reprocess errors' TYPE 'E'.
  ENDIF.

* --- plants -----------------------------------------------------------
  SELECT SINGLE werks FROM t001w INTO @DATA(lv_w)
    WHERE werks = @p_wsrc.
  IF sy-subrc <> 0.
    MESSAGE |Source plant { p_wsrc } does not exist (T001W)| TYPE 'E'.
  ENDIF.

  SELECT SINGLE werks FROM t001w INTO @lv_w
    WHERE werks = @p_wdst.
  IF sy-subrc <> 0.
    MESSAGE |Target plant { p_wdst } does not exist (T001W)| TYPE 'E'.
  ENDIF.

  IF p_wsrc = p_wdst.
    MESSAGE 'Source and target plant must be different' TYPE 'E'.
  ENDIF.

* --- mandatory on execution (not OBLIGATORY: the delete path needs
*     neither)                                                [v0.3-23]
  IF p_budat IS INITIAL.
    MESSAGE 'Posting date is required' TYPE 'E'.
  ENDIF.

* --- storage-location mapping for the plant pair             [v0.6-41]
  SELECT SINGLE lgort_src FROM zptp_sloc_map INTO @DATA(lv_m)
    WHERE werks_src = @p_wsrc AND werks_dst = @p_wdst.
  IF sy-subrc <> 0.
    MESSAGE |No storage location mapping from plant { p_wsrc } to plant { p_wdst } | &&
            |in table ZPTP_SLOC_MAP| TYPE 'E'.
  ENDIF.

* --- transfer mode 4 (project stock): no input file           [v1.9]
  IF p_xprj = abap_true.
    IF p_reprc = abap_true.
      PERFORM f_check_screen_reprc.
    ENDIF.
    RETURN.
  ENDIF.

* --- option 2 without input file: no file checks             [v1.39]
  PERFORM f_check_nofile.
  IF p_nofil = abap_true.              " option 2 here (F_CHECK_NOFILE)
    IF p_reprc = abap_true.
      PERFORM f_check_screen_reprc.
    ENDIF.
    RETURN.
  ENDIF.

* --- separator --------------------------------------------------------
  IF p_sep IS INITIAL.
    MESSAGE 'A field separator is required' TYPE 'E'.
  ENDIF.

* --- input file -------------------------------------------------------
  IF p_file IS INITIAL.
    MESSAGE 'Please specify the input file path' TYPE 'E'.
  ENDIF.

* --- file name vs stock type transferred                      [v1.11]
  PERFORM f_check_file_name.

  IF p_srv = abap_true.
    OPEN DATASET p_file FOR INPUT IN TEXT MODE ENCODING DEFAULT.
    IF sy-subrc <> 0.
      MESSAGE |Input file not found or not readable on the application server: { p_file }| TYPE 'E'.
    ENDIF.
    CLOSE DATASET p_file.
  ELSE.
    DATA lv_exists TYPE abap_bool.
    CALL METHOD cl_gui_frontend_services=>file_exist
      EXPORTING  file   = p_file
      RECEIVING  result = lv_exists
      EXCEPTIONS OTHERS = 1.
    IF sy-subrc = 0 AND lv_exists = abap_false.
      MESSAGE |Local input file not found: { p_file }| TYPE 'E'.
    ENDIF.
  ENDIF.

* --- restart ----------------------------------------------------------
  IF p_reprc = abap_true.
    PERFORM f_check_screen_reprc.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_CHECK_FILE_NAME                                 [v1.11]
*&      The name of the input file (path excluded, upper case) must
*&      match the stock type transferred, so that a file extracted for
*&      another stock type is not posted by mistake:
*&        1 unrestricted -> UNRESTRICTED
*&        2 blocked      -> BLOCK
*&        3 QI w/o lot   -> QI, but not QI_LOT (QI held by inspection
*&                          lots, extracted by the utility option 4)
*&      Skipped when P_NOFNM is ticked, and in transfer mode 4 (no file).
*&---------------------------------------------------------------------*
FORM f_check_file_name.
  DATA: lv_name TYPE string,
        lv_ok   TYPE abap_bool,
        lv_rule TYPE string.

  CHECK p_nofnm = abap_false AND p_xprj = abap_false AND p_file IS NOT INITIAL.

* file name without the directory (server '/', PC '\')
  lv_name = p_file.
  FIND ALL OCCURRENCES OF REGEX '[/\\]' IN lv_name MATCH OFFSET DATA(lv_off).
  IF sy-subrc = 0.
    lv_name = substring( val = lv_name off = lv_off + 1 ).
  ENDIF.
  TRANSLATE lv_name TO UPPER CASE.

  CASE abap_true.
    WHEN p_xunr.
      lv_ok   = xsdbool( lv_name CS 'UNRESTRICTED' ).
      lv_rule = `contain UNRESTRICTED (stock type 1 - unrestricted)`.
    WHEN p_xblk.
      lv_ok   = xsdbool( lv_name CS 'BLOCK' ).
      lv_rule = `contain BLOCK (stock type 2 - blocked)`.
    WHEN p_xqi.
      lv_ok   = xsdbool( lv_name CS 'QI' AND lv_name NS 'QI_LOT' ).
      lv_rule = `contain QI but not QI_LOT (stock type 3 - QI without inspection lot)`.
    WHEN OTHERS.
      RETURN.
  ENDCASE.

  IF lv_ok = abap_false.
    MESSAGE |File name { lv_name } does not match the stock type: it must { lv_rule }. | &&
            |Tick "Deactivate file name check" to bypass| TYPE 'E'.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_CHECK_SCREEN_REPRC                              [v1.9]
*&      Reprocess errors: the RUN_ID must be given and exist in the log.
*&---------------------------------------------------------------------*
FORM f_check_screen_reprc.
  IF p_runid IS INITIAL.
    MESSAGE 'Reprocess-errors requires an existing RUN_ID' TYPE 'E'.
  ENDIF.
  SELECT SINGLE run_id FROM zptp_mov_exec INTO @DATA(lv_r)
    WHERE run_id = @p_runid.
  IF sy-subrc <> 0.
    MESSAGE |RUN_ID { p_runid } does not exist in ZPTP_MOV_EXEC| TYPE 'E'.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_CHECK_NOFILE                                    [v1.39]
*&      P_NOFIL "No input file": option 2 only (transfer mode 4 reads no
*&      file anyway and ignores it). Without a file nothing is excluded,
*&      so the run must be restricted by Material, Batch or Material type
*&      (Material = * selects every material on purpose). Called by
*&      F_CHECK_SCREEN and again at START-OF-SELECTION, because a job
*&      scheduled directly (SM36, variant) does not pass the screen
*&      checks. An error ends the run (the job) before anything is read.
*&---------------------------------------------------------------------*
FORM f_check_nofile.
  CHECK p_nofil = abap_true AND p_xprj = abap_false.
  IF p_nonspl = abap_false.
    MESSAGE 'No input file applies to option 2 (Non split valuation materials) only'
            TYPE 'E'.
  ENDIF.
  IF s_matnr[] IS INITIAL AND s_charg[] IS INITIAL AND s_mtart[] IS INITIAL.
    MESSAGE 'No input file: restrict the run by Material, Batch or Material type (Material * = all)'
            TYPE 'E'.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_DIRECTION_SWITCH                                [v1.41]
*&      PAI of the direction radio buttons (USER-COMMAND DIR): sets the
*&      proposals of the direction chosen, shown at the next PBO.
*&        Transfer mode: source 8P01, target 8Q01, option 1, file
*&                       (the selection screen defaults, as before);
*&        Backward mode: source 8Q01, target 8P01, option 2 without
*&                       input file (both fixed, AT SELECTION-SCREEN
*&                       OUTPUT; the plants stay editable); P_NOVT,
*&                       P_NOQTY, P_FONLY, P_FQTY cleared and greyed
*&                       out (option 1 only, ignored by option 2).
*&      Only when the direction is clicked: other user commands keep the
*&      values typed.
*&---------------------------------------------------------------------*
FORM f_direction_switch.
  CHECK sy-ucomm = 'DIR'.
  IF p_bwd = abap_true.
    p_wsrc   = gc_werks_new.
    p_wdst   = gc_werks_old.
    p_split  = abap_false.
    p_nonspl = abap_true.
    p_nofil  = abap_true.
*   option 1 checkboxes, ignored by option 2: cleared and greyed out
    CLEAR: p_novt, p_noqty, p_fonly, p_fqty.
  ELSE.
    p_wsrc   = gc_werks_old.
    p_wdst   = gc_werks_new.
    p_split  = abap_true.
    p_nonspl = abap_false.
    p_nofil  = abap_false.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_CHECK_DIRECTION                                 [v1.41]
*&      Backward mode runs option 2 without input file. The screen fixes
*&      both; checked again (F_CHECK_SCREEN and START-OF-SELECTION) for
*&      a variant or a job scheduled directly that would hold other
*&      values. The plants are not checked: 8Q01 -> 8P01 is a proposal.
*&---------------------------------------------------------------------*
FORM f_check_direction.
  CHECK p_bwd = abap_true.
  IF p_nonspl = abap_false OR p_nofil = abap_false.
    MESSAGE 'Backward mode runs option 2 (Non split valuation materials) with No input file'
            TYPE 'E'.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_SUBMIT_JOB                                      [v1.5]
*&      P_JOB: the report submits itself, with every value of the
*&      selection screen (RS_REFRESH_FROM_SELECTOPTIONS), as a background
*&      job started immediately. The job gets P_JOB and P_CLR blank (the
*&      logs, if asked, were already emptied in dialog) and a RUN_ID,
*&      generated here when none was entered, so that the user knows it.
*&      Releasing a job needs the authorization S_BTCH_JOB (RELE).
*&---------------------------------------------------------------------*
FORM f_submit_job.
  DATA: lt_sel      TYPE STANDARD TABLE OF rsparams,
        lv_jobname  TYPE tbtcjob-jobname VALUE 'ZPTP_SPLIT_VAL_MIG',
        lv_jobcount TYPE tbtcjob-jobcount,
        lv_rel      TYPE c,
        lv_runid    TYPE zdelot_run_id,
        lv_text     TYPE string.

  CALL FUNCTION 'RS_REFRESH_FROM_SELECTOPTIONS'
    EXPORTING  curr_report     = sy-repid
    TABLES     selection_table = lt_sel
    EXCEPTIONS not_found       = 1
               no_report       = 2
               OTHERS          = 3.
  IF sy-subrc <> 0.
    MESSAGE 'The selection could not be read for the background job' TYPE 'E'.
  ENDIF.

* RUN_ID known before the job starts
  lv_runid = COND #( WHEN p_runid IS NOT INITIAL THEN p_runid
                     ELSE |HBM{ sy-datum }{ sy-uzeit }| ).
  LOOP AT lt_sel ASSIGNING FIELD-SYMBOL(<ls_sel>).
    CASE <ls_sel>-selname.
      WHEN 'P_JOB' OR 'P_CLR'.
        CLEAR <ls_sel>-low.
      WHEN 'P_RUNID'.
        <ls_sel>-low = lv_runid.
    ENDCASE.
  ENDLOOP.

  CALL FUNCTION 'JOB_OPEN'
    EXPORTING  jobname          = lv_jobname
    IMPORTING  jobcount         = lv_jobcount
    EXCEPTIONS cant_create_job  = 1
               invalid_job_data = 2
               jobname_missing  = 3
               OTHERS           = 4.
  IF sy-subrc <> 0.
    MESSAGE |Background job could not be created (JOB_OPEN, return code { sy-subrc })| TYPE 'E'.
  ENDIF.

  SUBMIT (sy-repid)
    WITH SELECTION-TABLE lt_sel
    VIA JOB lv_jobname NUMBER lv_jobcount
    AND RETURN.
  IF sy-subrc <> 0.
    MESSAGE |The report could not be added to job { lv_jobname } (return code { sy-subrc })| TYPE 'E'.
  ENDIF.

  CALL FUNCTION 'JOB_CLOSE'
    EXPORTING  jobcount             = lv_jobcount
               jobname              = lv_jobname
               strtimmed            = abap_true
    IMPORTING  job_was_released     = lv_rel
    EXCEPTIONS cant_start_immediate = 1
               invalid_startdate    = 2
               jobname_missing      = 3
               job_close_failed     = 4
               job_nosteps          = 5
               job_notex            = 6
               lock_failed          = 7
               invalid_target       = 8
               OTHERS               = 9.
  IF sy-subrc <> 0.
    lv_text = |Job { lv_jobname } ({ lv_jobcount }) created but not started (return code | &&
              |{ sy-subrc }) - release it in SM37. RUN_ID { lv_runid }|.
    MESSAGE lv_text TYPE 'S' DISPLAY LIKE 'W'.
  ELSEIF lv_rel <> abap_true.
    lv_text = |Job { lv_jobname } ({ lv_jobcount }) scheduled but not released (authorization | &&
              |S_BTCH_JOB) - release it in SM37. RUN_ID { lv_runid }|.
    MESSAGE lv_text TYPE 'S' DISPLAY LIKE 'W'.
  ELSE.
    lv_text = |Job { lv_jobname } ({ lv_jobcount }) started, RUN_ID { lv_runid }| &&
              |{ COND string( WHEN p_test = abap_true THEN ` (simulation)` ) } - follow it in SM37; | &&
              |log in ZPTP_MOV_EXEC|.
    MESSAGE lv_text TYPE 'S'.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_INIT   (resolve RUN_ID + sequence + mode)
*&---------------------------------------------------------------------*
FORM f_init.

  CLEAR: gt_out, gt_mov_log, gv_posnr, gt_lgort_dst, gt_sloc_map.

* storage locations of the target plant                     [v0.4-27]
  SELECT lgort FROM t001l INTO TABLE @gt_lgort_dst
    WHERE werks = @p_wdst.

* storage-location mapping for the plant pair                [v0.6-41]
  SELECT lgort_src, lgort_dst FROM zptp_sloc_map
    INTO CORRESPONDING FIELDS OF TABLE @gt_sloc_map
    WHERE werks_src = @p_wsrc
      AND werks_dst = @p_wdst.

* Option 2 always runs its own checks: P_NOVT is ignored  [v0.7, v1.40]
  gv_xfer = COND #( WHEN p_xblk = abap_true THEN gc_xfer_blk
                    WHEN p_xqi  = abap_true THEN gc_xfer_qi
                    WHEN p_xprj = abap_true THEN gc_xfer_prj          " [v1.9]
                    ELSE gc_xfer_unr ).
  gv_move_txt = SWITCH #( gv_xfer
                          WHEN gc_xfer_blk THEN 'blocked stock'
                          WHEN gc_xfer_qi  THEN 'QI stock without inspection lot'
                          WHEN gc_xfer_prj THEN 'project stock (Q, unrestricted)'
                          ELSE 'unrestricted stock' ).

* the file is compared with the stock being moved              [v1.7]
  gv_scope_txt = gv_move_txt.

* RUN_MODE of the log: D = valuation type check deactivated (P_NOVT,
* option 1, modes 1 - 3), F = all checks; mode 4 has no file and always
* checks                                                [v1.9, v1.40]
  gv_run_mode = COND #( WHEN p_novt = abap_true AND p_split = abap_true
                                                AND gv_xfer <> gc_xfer_prj
                        THEN gc_mode_dir ELSE gc_mode_full ).

* mode 4: fiscal year and valuation type rules            [v1.9]
  IF gv_xfer = gc_xfer_prj.
    PERFORM f_read_valtype_rules.
  ENDIF.

* RUN_ID: use given one or generate a new base id.
  IF p_runid IS INITIAL.
    gv_run_id = |HBM{ sy-datum }{ sy-uzeit }|.    " new base RUN_ID
  ELSE.
    gv_run_id = p_runid.
  ENDIF.

* Sequence: next incremental attempt for this RUN_ID.
  SELECT MAX( run_seq ) INTO @DATA(lv_maxseq)
    FROM zptp_mov_exec
    WHERE run_id = @gv_run_id.
  IF sy-subrc = 0 AND lv_maxseq IS NOT INITIAL.
    gv_run_seq = lv_maxseq + 1.
  ELSE.
    gv_run_seq = 1.
  ENDIF.

  WRITE: / 'HBM Split Valuation'.
  IF p_bwd = abap_true.                                         " [v1.41]
    WRITE: / 'Backward mode: stock back from plant', p_wsrc, 'to plant', p_wdst.
  ENDIF.
  WRITE: / 'RUN_ID:', gv_run_id, 'Seq:', gv_run_seq,
           'Valuation type check:', COND string( WHEN gv_run_mode = gc_mode_dir   " [v1.40]
                                                 THEN 'OFF' ELSE 'ON' ).
  IF gv_xfer = gc_xfer_prj.                                     " [v1.9]
    WRITE: / 'Option: project stock, no input file - quantities from MSPR,',
             'valuation type from plant', p_wdst, '/ ZPTP_301_VALTYPE (fiscal year of the first',
             'movement, else of the posting date', gv_gjahr_bud, ')'.
    WRITE: / 'Stock moved:', gv_move_txt, '(301 Q, same WBS element)'.
  ELSE.
  WRITE: / 'Option:', COND string( WHEN p_nonspl = abap_true AND p_nofil = abap_true   " [v1.39]
                                   THEN '2 - Non split valuation materials, no input file'
                                   WHEN p_nonspl = abap_true
                                   THEN '2 - Non split valuation materials'
                                   ELSE '1 - Split Valuation Materials' ).
  WRITE: / 'Stock moved:', gv_move_txt,
           SWITCH string( gv_xfer WHEN gc_xfer_blk THEN '(343 / 301 / 344)'
                                  WHEN gc_xfer_qi  THEN '(321 / 301 / 322)'
                                  ELSE '(301)' ).
  WRITE: / 'Stock checked:', gv_scope_txt,
           COND string( WHEN p_noqty = abap_true
                        THEN '- quantity check vs file DEACTIVATED' ELSE '' ),
           COND string( WHEN p_nofnm = abap_true
                        THEN '- file name check DEACTIVATED' ELSE '' ),
           COND string( WHEN p_fqty = abap_true AND p_split = abap_true      " [v1.12]
                        THEN '- quantities FORCED to the stock of the source plant' ELSE '' ),
           COND string( WHEN p_fonly = abap_true AND p_split = abap_true     " [v1.33]
                        THEN '- ONLY the file items found in the source plant' ELSE '' ).
  ENDIF.
  WRITE: / 'Execution:', COND string( WHEN p_onl = abap_true                " [v1.13]
                                     THEN 'ONLINE - lines posted one by one from the list'
                                     ELSE 'BACKGROUND - all lines in one run' ).
  WRITE: / 'Transfer:', p_wsrc, '->', p_wdst, '(storage locations mapped by ZPTP_SLOC_MAP)',
           'Posting date:', p_budat.
  IF p_test = abap_true.
    WRITE: / '*** SIMULATION (TESTRUN) - no posting ***' COLOR COL_TOTAL,
             COND string( WHEN p_nolog = abap_true                         " [v1.34]
                          THEN '- NO LOG: result in this list only, nothing written to ZPTP_MOV_EXEC'
                          ELSE '' ).
  ENDIF.
  SKIP.

* run parameters, logged once per run                         [v1.1]
  PERFORM f_log_run_params.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_LOG_RUN_PARAMS                                  [v1.1]
*&      One ZPTP_MOV_EXEC row (ZPTP_SPLIT_VAL 054) holding the parameters
*&      that change what is checked and moved, so that a run can be
*&      understood from the log alone.
*&---------------------------------------------------------------------*
FORM f_log_run_params.
  DATA ls_out TYPE gty_out.

  ls_out-status  = gc_st_warn.
  ls_out-bwart   = SWITCH #( gv_xfer WHEN gc_xfer_blk THEN '343'
                                      WHEN gc_xfer_qi  THEN '321'
                                      ELSE gc_mov_type ).
  IF gv_xfer = gc_xfer_prj.                                     " [v1.9]
    ls_out-message = |Run parameters: { COND string( WHEN p_bwd = abap_true THEN `BACKWARD, ` ) }| &&
                     |transfer mode 4 project stock (301 Q, same WBS element), | &&
                     |no input file, valuation type: batch of { p_wdst } or ZPTP_301_VALTYPE | &&
                     |(FY of 1st movement, else of posting date { gv_gjahr_bud }; | &&
                     |{ lines( gt_vtrule ) } entries)| &&
                     |{ COND string( WHEN p_reprc = abap_true THEN ', reprocess errors only' ) }| &&
                     |{ COND string( WHEN p_maxmt > 0 THEN |, max. { p_maxmt } materials| ) }| &&
                     |{ COND string( WHEN p_onl = abap_true THEN ', ONLINE' ) }|.         " [v1.13]
    PERFORM f_add_log USING gc_msgid '054' 'W' CHANGING ls_out.
    RETURN.
  ENDIF.
* option first: MSGTX keeps 200 characters                   [v1.39]
  ls_out-message = |Run parameters: { COND string( WHEN p_bwd = abap_true THEN `BACKWARD, ` ) }| &&   " [v1.41]
                   |option { COND string( WHEN p_nonspl = abap_true AND p_nofil = abap_true
                                                          THEN '2 non split, NO INPUT FILE'
                                                          WHEN p_nonspl = abap_true
                                                          THEN '2 non split' ELSE '1 split' ) }| &&
                   |, transfer mode { SWITCH string( gv_xfer
                                        WHEN gc_xfer_blk THEN '2 blocked (343/301/344)'
                                        WHEN gc_xfer_qi  THEN '3 QI without lot (321/301/322)'
                                        ELSE '1 unrestricted (301)' ) }| &&
                   |, stock checked: { gv_scope_txt }| &&
                   |, quantity check vs file: { COND string( WHEN p_noqty = abap_true
                                                             THEN 'OFF' ELSE 'ON' ) }| &&
                   |, only file items: { COND string( WHEN p_fonly = abap_true AND p_split = abap_true
                                                      THEN 'YES' ELSE 'NO' ) }| &&           " [v1.33]
                   |, file name check: { COND string( WHEN p_nofnm = abap_true
                                                      THEN 'OFF' ELSE 'ON' ) }| &&
                   |, quantity: { COND string( WHEN p_fqty = abap_true AND p_split = abap_true
                                               THEN |forced to stock of { p_wsrc }|
                                               ELSE 'from file' ) }| &&                    " [v1.12]
                   |, valuation type check: { COND string( WHEN gv_run_mode = gc_mode_dir
                                                           THEN 'OFF' ELSE 'ON' ) }| &&
                   |, log: { COND string( WHEN p_test = abap_true AND p_nolog = abap_true
                                          THEN 'OFF (simulation without log)' ELSE 'ON' ) }| &&   " [v1.34]
                   |, zero-stock batches: { COND string( WHEN p_zbat = abap_true
                                                         THEN 'YES' ELSE 'NO' ) }| &&
                   |{ COND string( WHEN p_reprc = abap_true THEN ', reprocess errors only' ) }| &&
                   |{ COND string( WHEN p_maxmt > 0 THEN |, max. { p_maxmt } materials| ) }| &&
                   |{ COND string( WHEN p_onl = abap_true THEN ', ONLINE' ) }|.           " [v1.13]
  PERFORM f_add_log USING gc_msgid '054' 'W' CHANGING ls_out.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_CLEAR_LOGS   (option P_CLR)
*&      Empties both log tables before the run. Needs the table
*&      authorization on both tables and a confirmation in dialog.
*&      The rows of runs that posted documents are removed as well.
*&---------------------------------------------------------------------*
FORM f_clear_logs CHANGING cv_ok TYPE abap_bool.

  DATA lv_answer TYPE c.

  cv_ok = abap_false.

  AUTHORITY-CHECK OBJECT 'S_TABU_NAM'
    ID 'ACTVT' FIELD '02'
    ID 'TABLE' FIELD 'ZPTP_MOV_EXEC'.
  IF sy-subrc <> 0.
    MESSAGE 'No authorization to empty the log (S_TABU_NAM, ZPTP_MOV_EXEC)'
            TYPE 'S' DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.
  AUTHORITY-CHECK OBJECT 'S_TABU_NAM'
    ID 'ACTVT' FIELD '02'
    ID 'TABLE' FIELD 'ZPTP_BATCH_EXT'.
  IF sy-subrc <> 0.
    MESSAGE 'No authorization to empty the log (S_TABU_NAM, ZPTP_BATCH_EXT)'
            TYPE 'S' DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.

* a background job cannot answer a popup: the option itself is the
* confirmation there
  IF sy-batch = abap_false.
    CALL FUNCTION 'POPUP_TO_CONFIRM'
      EXPORTING
        titlebar      = 'Empty the log tables'
        text_question = 'All rows of ZPTP_MOV_EXEC and ZPTP_BATCH_EXT will be deleted, '
                     && 'including the log of runs that posted documents. Continue?'
        text_button_1 = 'Delete all'
        text_button_2 = 'Cancel'
        default_button = '2'
      IMPORTING
        answer        = lv_answer.
    IF lv_answer <> '1'.
      MESSAGE 'Run cancelled: the log tables were not emptied' TYPE 'S' DISPLAY LIKE 'W'.
      RETURN.
    ENDIF.
  ENDIF.

* Emptying both tables is the purpose of this option (P_CLR): the
* missing WHERE condition is intended. Guarded by S_TABU_NAM above and,
* in dialog, by the confirmation popup. ATC exemption: CI_NOWHERE.
*                                                              [v1.36]
  DELETE FROM zptp_mov_exec.                              "#EC CI_NOWHERE
  DATA(lv_mov) = sy-dbcnt.
  DELETE FROM zptp_batch_ext.                             "#EC CI_NOWHERE
  DATA(lv_ext) = sy-dbcnt.
  COMMIT WORK.

  MESSAGE |Log emptied: { lv_mov } ZPTP_MOV_EXEC rows, { lv_ext } ZPTP_BATCH_EXT rows deleted|
          TYPE 'S'.
  cv_ok = abap_true.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_DELETE_RUN   (maintenance - Z tables only)
*&---------------------------------------------------------------------*
FORM f_delete_run.

  DATA lv_answer TYPE c.

* The log is the audit trail of the migration: deletion needs the table
* authorization, and a run that posted documents is kept.  [v0.3-22]
  AUTHORITY-CHECK OBJECT 'S_TABU_NAM'
    ID 'ACTVT' FIELD '02'
    ID 'TABLE' FIELD 'ZPTP_MOV_EXEC'.
  IF sy-subrc <> 0.
    MESSAGE 'No authorization to delete the log (S_TABU_NAM, ZPTP_MOV_EXEC)'
            TYPE 'S' DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.

* any row carrying a real document (status S, or W when the last of the
* three movements of transfer modes 2 / 3 failed)            [v1.0]
  SELECT SINGLE posnr FROM zptp_mov_exec INTO @DATA(lv_posted)
    WHERE run_id  = @p_runid
      AND status  IN (@gc_st_ok, @gc_st_warn)
      AND mblnr   <> @space
      AND mblnr   <> 'SIMULATED'
      AND testrun = @space.
  IF sy-subrc = 0.
    MESSAGE |RUN_ID { p_runid } holds posted material documents - its log cannot be deleted|
            TYPE 'S' DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.

  CALL FUNCTION 'POPUP_TO_CONFIRM'
    EXPORTING
      titlebar      = 'Delete RUN_ID from Z tables'
      text_question = |Delete all Z-table entries for RUN_ID { p_runid }? | &&
                      |No stock movement is performed.|
      text_button_1 = 'Delete'
      text_button_2 = 'Cancel'
    IMPORTING
      answer        = lv_answer.

  IF lv_answer <> '1'.
    MESSAGE 'Deletion cancelled' TYPE 'S'.
    RETURN.
  ENDIF.

  DELETE FROM zptp_mov_exec  WHERE run_id = p_runid.
  DATA(lv_mov) = sy-dbcnt.
  DELETE FROM zptp_batch_ext WHERE run_id = p_runid.
  DATA(lv_ext) = sy-dbcnt.
  COMMIT WORK.

  MESSAGE |RUN_ID { p_runid } deleted: { lv_mov } mov. rows, { lv_ext } batch rows|
          TYPE 'S'.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_READ_INPUT   (dispatch server / local)
*&---------------------------------------------------------------------*
FORM f_read_input CHANGING ct_raw TYPE gtt_input_raw.
  DATA lt_lines TYPE STANDARD TABLE OF string.
* again here: a background job does not pass AT SELECTION-SCREEN [v1.11]
  PERFORM f_check_file_name.
  IF p_loc = abap_true.
    PERFORM f_read_lines_local  CHANGING lt_lines.
  ELSE.
    PERFORM f_read_lines_server CHANGING lt_lines.
  ENDIF.
  PERFORM f_parse_lines USING lt_lines CHANGING ct_raw.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_READ_LINES_SERVER
*&---------------------------------------------------------------------*
FORM f_read_lines_server CHANGING ct_lines TYPE stringtab.
  DATA lv_line TYPE string.
  OPEN DATASET p_file FOR INPUT IN TEXT MODE ENCODING DEFAULT.
  IF sy-subrc <> 0.
    MESSAGE |Cannot open input file on server: { p_file }| TYPE 'E'.
  ENDIF.
  DO.
    READ DATASET p_file INTO lv_line.
    IF sy-subrc <> 0. EXIT. ENDIF.
    APPEND lv_line TO ct_lines.
  ENDDO.
  CLOSE DATASET p_file.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_READ_LINES_LOCAL   (GUI_UPLOAD)
*&---------------------------------------------------------------------*
FORM f_read_lines_local CHANGING ct_lines TYPE stringtab.
* Read as bytes and decode here: GUI_UPLOAD in ASC mode uses the code
* page of the SAP GUI, which damages μ / ρ in a UTF-8 file (the file
* written by ZPTP_SPLIT_VAL_MIG_UTILITY is UTF-8). UTF-8 first, then
* Windows-1252 for a file saved by an older Excel.             [v0.8]
  DATA: lt_bin  TYPE STANDARD TABLE OF x255,
        lv_len  TYPE i,
        lv_xstr TYPE xstring,
        lv_text TYPE string,
        lv_fn   TYPE string.
  lv_fn = p_file.
  CALL METHOD cl_gui_frontend_services=>gui_upload
    EXPORTING  filename = lv_fn
               filetype = 'BIN'
    IMPORTING  filelength = lv_len
    CHANGING   data_tab = lt_bin
    EXCEPTIONS file_open_error = 1 file_read_error = 2 no_batch = 3
               gui_refuse_filetransfer = 4 invalid_type = 5 no_authority = 6
               unknown_error = 7 bad_data_format = 8 header_not_allowed = 9
               separator_not_allowed = 10 header_too_long = 11
               unknown_dp_error = 12 access_denied = 13 dp_out_of_memory = 14
               disk_full = 15 dp_timeout = 16 not_supported_by_gui = 17
               error_no_gui = 18 OTHERS = 19.
  IF sy-subrc <> 0.
    MESSAGE |Cannot read local input file { p_file } (rc={ sy-subrc })| TYPE 'E'.
  ENDIF.
  CALL FUNCTION 'SCMS_BINARY_TO_XSTRING'
    EXPORTING  input_length = lv_len
    IMPORTING  buffer       = lv_xstr
    TABLES     binary_tab   = lt_bin
    EXCEPTIONS failed       = 1 OTHERS = 2.
  IF sy-subrc <> 0.
    MESSAGE |Cannot convert local input file { p_file }| TYPE 'E'.
  ENDIF.

  TRY.
      cl_abap_conv_in_ce=>create( encoding    = 'UTF-8'
                                  ignore_cerr = abap_false
                                  input       = lv_xstr )->read( IMPORTING data = lv_text ).
    CATCH cx_root.
      TRY.
          cl_abap_conv_in_ce=>create( encoding    = '1160'      " Windows-1252
                                      ignore_cerr = abap_true
                                      input       = lv_xstr )->read( IMPORTING data = lv_text ).
        CATCH cx_root.
          MESSAGE |Cannot decode local input file { p_file }| TYPE 'E'.
      ENDTRY.
  ENDTRY.

* byte order mark, carriage returns
  IF lv_text IS NOT INITIAL AND lv_text(1) = cl_abap_conv_in_ce=>uccp( 'FEFF' ).
    lv_text = lv_text+1.
  ENDIF.
  REPLACE ALL OCCURRENCES OF cl_abap_char_utilities=>cr_lf
          IN lv_text WITH cl_abap_char_utilities=>newline.
  SPLIT lv_text AT cl_abap_char_utilities=>newline INTO TABLE ct_lines.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_PARSE_LINES                                   [v0.2 - 5]
*&      Line 1 is treated as the header when its quantity field is not
*&      numeric. Every other unusable line is rejected with status E and
*&      logged, instead of being dropped silently.
*&---------------------------------------------------------------------*
FORM f_parse_lines USING it_lines TYPE stringtab
                   CHANGING ct_raw TYPE gtt_input_raw.
  DATA: lv_line  TYPE string,
        lt_field TYPE STANDARD TABLE OF string,
        ls_raw   TYPE gty_input_raw,
        ls_out   TYPE gty_out,
        lv_qty_c TYPE string,
        lv_idx   TYPE i,
        lv_num   TYPE abap_bool,
        lv_uom_ext TYPE meins,
        lv_uom_ok  TYPE abap_bool,
        lv_fmat    TYPE matnr.

  LOOP AT it_lines INTO lv_line.

    lv_idx = sy-tabix.

*   invisible characters (carriage return of a Windows file read on a
*   Unix server, byte order mark, non-breaking space) would stick to
*   the last field, the unit, and make it unknown            [v1.3]
    PERFORM f_clean_line CHANGING lv_line.

*   blank line -> ignored, no log
    IF lv_line IS INITIAL OR lv_line CO ' '.
      CONTINUE.
    ENDIF.

    SPLIT lv_line AT p_sep INTO TABLE lt_field.

*   --- structural check: 5 columns expected ---------------------------
    IF lines( lt_field ) < 5.
      IF lv_idx = 1.
        CONTINUE.                      " header with a different layout
      ENDIF.
      CLEAR ls_out.
      ls_out-status  = gc_st_err.
      ls_out-message = |Line { lv_idx }: { lines( lt_field ) } field(s) found, 5 expected | &&
                       |- check the separator '{ p_sep }' and the column count|.
      PERFORM f_add_log USING gc_msgid '009' 'E' CHANGING ls_out.
      CONTINUE.
    ENDIF.

    CLEAR ls_raw.
    READ TABLE lt_field INDEX 1 INTO ls_raw-matnr.
    READ TABLE lt_field INDEX 2 INTO ls_raw-charg.
    READ TABLE lt_field INDEX 3 INTO ls_raw-bwtar.
    READ TABLE lt_field INDEX 4 INTO lv_qty_c.
    READ TABLE lt_field INDEX 5 INTO ls_raw-meins.
    CONDENSE: ls_raw-matnr, ls_raw-charg, ls_raw-bwtar, ls_raw-meins, lv_qty_c.

*   --- quantity format ------------------------------------------------
    lv_num = COND #( WHEN lv_qty_c CO ' 0123456789.,-' AND lv_qty_c CA '0123456789'
                     THEN abap_true ELSE abap_false ).

*   --- option 2: every material carried by the file is excluded, even
*   when its line is rejected below or filtered out by S_CHARG. The
*   header line is not a material.                              [v0.7]
    IF p_nonspl = abap_true AND NOT ( lv_idx = 1 AND lv_num = abap_false ).
      lv_fmat = ls_raw-matnr.
      CALL FUNCTION 'CONVERSION_EXIT_MATN1_INPUT'
        EXPORTING  input        = lv_fmat
        IMPORTING  output       = lv_fmat
        EXCEPTIONS length_error = 1
                   OTHERS       = 2.
      IF sy-subrc = 0 AND lv_fmat IS NOT INITIAL.
        INSERT lv_fmat INTO TABLE gt_file_matnr.
      ENDIF.
    ENDIF.

    IF lv_num = abap_false.
      IF lv_idx = 1.
        CONTINUE.                      " header line -> skipped silently
      ENDIF.
      CLEAR ls_out.
      ls_out-matnr   = ls_raw-matnr.
      ls_out-charg   = ls_raw-charg.
      ls_out-bwtar   = ls_raw-bwtar.
      ls_out-meins   = ls_raw-meins.
      ls_out-status  = gc_st_err.
      ls_out-message = |Line { lv_idx }: quantity '{ lv_qty_c }' is not numeric - line rejected|.
      PERFORM f_add_log USING gc_msgid '007' 'E' CHANGING ls_out.
      CONTINUE.
    ENDIF.

    REPLACE ALL OCCURRENCES OF ',' IN lv_qty_c WITH '.'.
*   the character check above accepts patterns such as '1-2' or '1.2.3',
*   which still raise a conversion exception: catch it rather than dump
    TRY.
        ls_raw-menge = lv_qty_c.
      CATCH cx_sy_conversion_no_number.
        CLEAR ls_out.
        ls_out-matnr   = ls_raw-matnr.
        ls_out-charg   = ls_raw-charg.
        ls_out-bwtar   = ls_raw-bwtar.
        ls_out-meins   = ls_raw-meins.
        ls_out-status  = gc_st_err.
        ls_out-message = |Line { lv_idx }: quantity '{ lv_qty_c }' cannot be converted - line rejected|.
        PERFORM f_add_log USING gc_msgid '007' 'E' CHANGING ls_out.
        CONTINUE.
    ENDTRY.

    CALL FUNCTION 'CONVERSION_EXIT_MATN1_INPUT'
      EXPORTING  input        = ls_raw-matnr
      IMPORTING  output       = ls_raw-matnr
      EXCEPTIONS length_error = 1
                 OTHERS       = 2.
    IF sy-subrc <> 0.                                       " [v0.3-24]
      CLEAR ls_out.
      ls_out-status  = gc_st_err.
      ls_out-message = |Line { lv_idx }: material number cannot be converted - line rejected|.
      PERFORM f_add_log USING gc_msgid '009' 'E' CHANGING ls_out.
      CONTINUE.
    ENDIF.
*   the unit is NOT upper-cased here: it would turn the micro sign / Greek
*   mu into a capital Mu that no unit knows; F_CONVERT_UNIT tries the
*   variants.                                                  [v0.8]
    TRANSLATE: ls_raw-charg TO UPPER CASE,
               ls_raw-bwtar TO UPPER CASE.

*   --- unit of measure: file (external) -> internal, e.g. PC -> ST ---
*   A blank unit is read later as the base unit.             [v0.3-19]
    IF ls_raw-meins IS NOT INITIAL.
      lv_uom_ext = ls_raw-meins.
      PERFORM f_convert_unit USING lv_uom_ext
                             CHANGING ls_raw-meins lv_uom_ok.
      IF lv_uom_ok = abap_false.
        CLEAR ls_out.
        ls_out-matnr     = ls_raw-matnr.
        ls_out-charg     = ls_raw-charg.
        ls_out-bwtar     = ls_raw-bwtar.
        ls_out-qty_input = ls_raw-menge.
        ls_out-status    = gc_st_err.
        ls_out-message   = |Line { lv_idx }: unit of measure '{ lv_uom_ext }' | &&
                           |({ strlen( lv_uom_ext ) } character(s)) unknown in language | &&
                           |{ sy-langu } and in English - line rejected|.
        PERFORM f_add_log USING gc_msgid '017' 'E' CHANGING ls_out.
        CONTINUE.
      ENDIF.
    ENDIF.

*   --- NO_BATCH declaration, or a tolerated placeholder -------------
    IF lcl_help=>is_no_batch( ls_raw-charg ) = abap_true.
*     declared convention: the material is not batch-managed in either
*     plant. Verified later against the material master.
      CLEAR ls_raw-charg.
      ls_raw-nobat = abap_true.
    ELSEIF lcl_help=>is_dummy_batch( ls_raw-charg ) = abap_true.
*     deviation from the convention, tolerated and reported
      CLEAR ls_raw-charg.
      ls_raw-norm = abap_true.
    ENDIF.

*   --- negative quantity ----------------------------------------------
    IF ls_raw-menge < 0.
      CLEAR ls_out.
      ls_out-matnr     = ls_raw-matnr.
      ls_out-charg     = ls_raw-charg.
      ls_out-bwtar     = ls_raw-bwtar.
      ls_out-qty_input = ls_raw-menge.
      ls_out-meins     = ls_raw-meins.
      ls_out-status    = gc_st_err.
      ls_out-message   = |Line { lv_idx }: negative quantity { ls_raw-menge } - line rejected|.
      PERFORM f_add_log USING gc_msgid '008' 'E' CHANGING ls_out.
      CONTINUE.
    ENDIF.

*   --- mandatory key fields -------------------------------------------
    IF ls_raw-matnr IS INITIAL OR ls_raw-bwtar IS INITIAL.
      CLEAR ls_out.
      ls_out-matnr     = ls_raw-matnr.
      ls_out-charg     = ls_raw-charg.
      ls_out-bwtar     = ls_raw-bwtar.
      ls_out-qty_input = ls_raw-menge.
      ls_out-meins     = ls_raw-meins.
      ls_out-status    = gc_st_err.
      ls_out-message   = |Line { lv_idx }: material and valuation type are mandatory - line rejected|.
      PERFORM f_add_log USING gc_msgid '009' 'E' CHANGING ls_out.
      CONTINUE.
    ENDIF.

*   selection-screen restriction
    CHECK ls_raw-matnr IN s_matnr AND ls_raw-charg IN s_charg.
    APPEND ls_raw TO ct_raw.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_CLEAN_LINE                                      [v1.3]
*&      Removes the characters a file line may carry that are not data:
*&      carriage return (Windows file read on a Unix server), byte order
*&      mark, zero-width space; a non-breaking space becomes a space.
*&---------------------------------------------------------------------*
FORM f_clean_line CHANGING cv_line TYPE string.
  DATA(lv_cr)   = substring( val = cl_abap_char_utilities=>cr_lf len = 1 ).
  DATA(lv_bom)  = CONV string( cl_abap_conv_in_ce=>uccp( 'FEFF' ) ).
  DATA(lv_zw)   = CONV string( cl_abap_conv_in_ce=>uccp( '200B' ) ).
  DATA(lv_nbsp) = CONV string( cl_abap_conv_in_ce=>uccp( '00A0' ) ).

  REPLACE ALL OCCURRENCES OF lv_cr  IN cv_line WITH ``.
  IF lv_bom IS NOT INITIAL.
    REPLACE ALL OCCURRENCES OF lv_bom IN cv_line WITH ``.
  ENDIF.
  IF lv_zw IS NOT INITIAL.
    REPLACE ALL OCCURRENCES OF lv_zw IN cv_line WITH ``.
  ENDIF.
  IF lv_nbsp IS NOT INITIAL.
    REPLACE ALL OCCURRENCES OF lv_nbsp IN cv_line WITH ` `.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_CONVERT_UNIT                                    [v0.8]
*&      External unit of the file -> internal unit. The value is tried as
*&      typed, then upper-cased, each time with the micro sign (U+00B5)
*&      and with the Greek small mu (U+03BC): both look the same on screen
*&      but are different characters, and the file may carry either one.
*&---------------------------------------------------------------------*
FORM f_convert_unit USING    iv_ext TYPE meins
                    CHANGING cv_int TYPE meins
                             cv_ok  TYPE abap_bool.

  DATA: lt_try   TYPE STANDARD TABLE OF string WITH DEFAULT KEY,
        lv_try   TYPE string,
        lv_ext   TYPE string,
        lv_inp   TYPE meins,
        lv_micro TYPE string,
        lv_mu    TYPE string,
        lv_capmu TYPE string.

  cv_ok    = abap_false.
  lv_micro = cl_abap_conv_in_ce=>uccp( '00B5' ).
  lv_mu    = cl_abap_conv_in_ce=>uccp( '03BC' ).
  lv_capmu = cl_abap_conv_in_ce=>uccp( '039C' ).

  DO 2 TIMES.
    lv_ext = iv_ext.
    IF sy-index = 2.
      lv_ext = to_upper( lv_ext ).
    ENDIF.
    lv_try = lv_ext.                              " as typed / upper-cased
    APPEND lv_try TO lt_try.
    lv_try = lv_ext.
    REPLACE ALL OCCURRENCES OF lv_mu    IN lv_try WITH lv_micro.
    REPLACE ALL OCCURRENCES OF lv_capmu IN lv_try WITH lv_micro.
    APPEND lv_try TO lt_try.
    lv_try = lv_ext.
    REPLACE ALL OCCURRENCES OF lv_micro IN lv_try WITH lv_mu.
    REPLACE ALL OCCURRENCES OF lv_capmu IN lv_try WITH lv_mu.
    APPEND lv_try TO lt_try.
  ENDDO.

* external unit in the logon language, then in English (the file may
* have been built by a user logged on in another language), then the
* internal unit itself (ST, ML ...)                            [v1.3]
  DATA(lt_lang) = VALUE string_table( ( CONV string( sy-langu ) ) ( `E` ) ).
  LOOP AT lt_try INTO lv_try.
    lv_inp = lv_try.
    LOOP AT lt_lang INTO DATA(lv_lang).
      CALL FUNCTION 'CONVERSION_EXIT_CUNIT_INPUT'
        EXPORTING  input          = lv_inp
                   language       = CONV sy-langu( lv_lang )
        IMPORTING  output         = cv_int
        EXCEPTIONS unit_not_found = 1
                   OTHERS         = 2.
      IF sy-subrc = 0.
        cv_ok = abap_true.
        RETURN.
      ENDIF.
    ENDLOOP.
    SELECT SINGLE msehi FROM t006 INTO @DATA(lv_msehi) WHERE msehi = @lv_inp.
    IF sy-subrc = 0.
      cv_int = lv_msehi.
      cv_ok  = abap_true.
      RETURN.
    ENDIF.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_READ_MARC                                    [v0.2 - 10]
*&      Batch-management flag and base unit of measure of the materials
*&      of the source plant. Read once, used by the batch normalisation
*&      and by the stock selection.
*&---------------------------------------------------------------------*
FORM f_read_marc.
* both plants: the source plant drives the stock selection, the target
* plant is needed to verify a NO_BATCH declaration        [v0.2 - 11]
* S_MTART is deliberately NOT applied here. Knowing the type of every
* material of the plant lets the program tell a material excluded by
* the selected types from one that is not extended to the plant, which
* two different messages depend on.                        [v0.2 - 13]
  SELECT c~matnr, c~werks, a~mtart, c~xchpf, a~xchpf AS xchpf_cl, a~meins
    INTO CORRESPONDING FIELDS OF TABLE @gt_marc
    FROM marc AS c
    INNER JOIN mara AS a ON a~matnr = c~matnr
    WHERE ( c~werks = @p_wsrc OR c~werks = @p_wdst )
      AND c~matnr IN @s_matnr.

* A material is batch-managed in a plant when the plant indicator is
* set, or when the client-level indicator makes it mandatory
* everywhere. Testing MARC-XCHPF alone would classify a material that
* is managed only at client level as non-batch.            [v0.2 - 12]
  LOOP AT gt_marc ASSIGNING FIELD-SYMBOL(<ls_mrc>).
    IF <ls_mrc>-xchpf = gc_xchpf OR <ls_mrc>-xchpf_cl = gc_xchpf.
      <ls_mrc>-batchmgd = abap_true.
    ENDIF.
  ENDLOOP.

* Valuation segments of the target plant, read once instead of one
* SELECT per line and per stock record                     [v0.3-25]
  DATA lt_mat_dst TYPE gtt_matnr.
  LOOP AT gt_marc INTO DATA(ls_mdst) WHERE werks = p_wdst.
    INSERT ls_mdst-matnr INTO TABLE lt_mat_dst.
  ENDLOOP.
  lcl_help=>load_mbew( iv_bwkey = p_wdst it_matnr = lt_mat_dst ).
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_FILTER_MTART                                 [v0.2 - 13]
*&      Restricts the input file to the material types selected. Lines
*&      whose material is unknown in the source plant are kept, so that
*&      they are still reported by ZPTP_SPLIT_VAL 006 or ZPTP_SPLIT_VAL 014 instead of
*&      disappearing silently.
*&---------------------------------------------------------------------*
FORM f_filter_mtart.

  DATA: ls_raw  TYPE gty_input_raw,
        ls_mrc  TYPE gty_marc,
        lt_keep TYPE gtt_input_raw.

  IF s_mtart[] IS INITIAL.
    RETURN.
  ENDIF.

  LOOP AT gt_input_raw INTO ls_raw.
    READ TABLE gt_marc INTO ls_mrc
         WITH KEY matnr = ls_raw-matnr werks = p_wsrc.
    IF sy-subrc = 0 AND ls_mrc-mtart NOT IN s_mtart.
      CONTINUE.                      " outside the selected material types
    ENDIF.
    APPEND ls_raw TO lt_keep.
  ENDLOOP.
  gt_input_raw = lt_keep.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_VALIDATE_NO_BATCH                            [v0.2 - 11]
*&      NO_BATCH in the batch column declares that the material is not
*&      batch-managed, neither in the source plant nor in the target
*&      plant. The declaration is verified against MARC-XCHPF of both
*&      plants before anything is posted, because it decides that no
*&      batch is created and that the 301 carries the valuation type
*&      alone. A declaration contradicted by the material master is a
*&      data problem and blocks the line with an explicit message,
*&      rather than surfacing later as a missing stock record.
*&---------------------------------------------------------------------*
FORM f_validate_no_batch.

  DATA: ls_raw TYPE gty_input_raw,
        ls_mrc TYPE gty_marc,
        lv_mat TYPE matnr.

* Nothing declared: no need to read the batch stock.
  READ TABLE gt_input_raw TRANSPORTING NO FIELDS WITH KEY nobat = abap_true.
  IF sy-subrc <> 0.
    RETURN.
  ENDIF.

* Materials that actually carry batch stock in the source
* plant. A material master can state that a material is not
* batch-managed while batches created earlier still hold stock; such a
* material cannot be transferred as a non-batch record, because the
* movement would have to address those batches.            [v0.2 - 12]
  DATA lt_with_batch TYPE gtt_matnr.                          " [v0.3-25]
  SELECT DISTINCT matnr INTO TABLE @lt_with_batch
    FROM mchb
    WHERE werks =  @p_wsrc
      AND matnr IN @s_matnr
      AND ( clabs > 0 OR cspem > 0 OR cinsm > 0 ).             " [v1.0]

  LOOP AT gt_input_raw INTO ls_raw WHERE nobat = abap_true.

    CLEAR: ls_raw-bad, ls_raw-badno, ls_raw-badtx.

*   --- source plant ------------------------------------------------
    READ TABLE gt_marc INTO ls_mrc
         WITH KEY matnr = ls_raw-matnr werks = p_wsrc.
    IF sy-subrc <> 0.
      ls_raw-bad   = abap_true.
      ls_raw-badno = '014'.
      ls_raw-badtx = |Material { ls_raw-matnr } is not extended to plant { p_wsrc }|.
    ELSEIF ls_mrc-batchmgd = abap_true.
      ls_raw-bad   = abap_true.
      ls_raw-badno = '013'.
      ls_raw-badtx = |Material { ls_raw-matnr } is batch-managed in plant { p_wsrc } | &&
                     |(MARC-XCHPF { ls_mrc-xchpf }, MARA-XCHPF { ls_mrc-xchpf_cl }) | &&
                     |but the input line declares NO_BATCH|.
    ELSE.
*     --- target plant ----------------------------------------------
      READ TABLE gt_marc INTO ls_mrc
           WITH KEY matnr = ls_raw-matnr werks = p_wdst.
      IF sy-subrc <> 0.
        ls_raw-bad   = abap_true.
        ls_raw-badno = '014'.
        ls_raw-badtx = |Material { ls_raw-matnr } is not extended to plant { p_wdst }|.
      ELSEIF ls_mrc-batchmgd = abap_true.
        ls_raw-bad   = abap_true.
        ls_raw-badno = '013'.
        ls_raw-badtx = |Material { ls_raw-matnr } is batch-managed in plant { p_wdst } | &&
                       |(MARC-XCHPF { ls_mrc-xchpf }, MARA-XCHPF { ls_mrc-xchpf_cl }) | &&
                       |but the input line declares NO_BATCH|.
      ELSE.
*       the master data agrees; confirm it against the stock itself
        READ TABLE lt_with_batch TRANSPORTING NO FIELDS
             WITH TABLE KEY table_line = ls_raw-matnr.
        IF sy-subrc = 0.
          ls_raw-bad   = abap_true.
          ls_raw-badno = '015'.
          ls_raw-badtx = |Material { ls_raw-matnr } declares NO_BATCH but holds | &&
                         |batch stock in plant { p_wsrc } (MCHB)|.
        ENDIF.
      ENDIF.
    ENDIF.

    IF ls_raw-bad = abap_true.
      MODIFY gt_input_raw FROM ls_raw.
*     remember the material, so that its stock is not reported a second
*     time by the reconciliation of step 5
      lv_mat = ls_raw-matnr.
      READ TABLE gt_badmat TRANSPORTING NO FIELDS WITH KEY table_line = lv_mat.
      IF sy-subrc <> 0.
        INSERT lv_mat INTO TABLE gt_badmat.
      ENDIF.
    ENDIF.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_RESOLVE_BATCH                            [v1.10, v1.35]
*&      Batch with "," or "." (v1.35): as written, else with the
*&      punctuation swapped (PUNCT = X, CHARG_FILE keeps the file value),
*&      else the line fails (062); both exist: original used, W row 063.
*&      Other batches: matched against the batches of the
*&      source plant (MCHA), before the aggregation since it changes the
*&      Material + Batch key:
*&        1. the batch normalised with leading zeros (0000000123);
*&        2. when that one does not exist, the batch without leading
*&           zeros (123);
*&        3. neither exists: the normalised batch is kept, and the line
*&           is reported by the usual checks (006 no stock).
*&      Non-numeric batches are left as written.
*&---------------------------------------------------------------------*
FORM f_resolve_batch.

  TYPES: BEGIN OF lty_key,
           matnr TYPE matnr,
           charg TYPE charg_d,
         END OF lty_key.
  DATA: lt_key   TYPE STANDARD TABLE OF lty_key WITH DEFAULT KEY,
        lt_mcha  TYPE SORTED TABLE OF lty_key WITH UNIQUE KEY matnr charg,
        ls_out   TYPE gty_out,
        lv_norm  TYPE charg_d,
        lv_strip TYPE charg_d,
        lv_alt   TYPE charg_d,
        lv_orig  TYPE abap_bool,
        lv_altok TYPE abap_bool.

* candidates of every line: batch with "," or "." as written and with
* the punctuation swapped [v1.35]; other batches normalised and
* without leading zeros [v1.10]
  LOOP AT gt_input_raw INTO DATA(ls_raw) WHERE charg IS NOT INITIAL AND bad = abap_false.
    IF ls_raw-charg CA ',.'.
      APPEND VALUE #( matnr = ls_raw-matnr charg = ls_raw-charg ) TO lt_key.
      APPEND VALUE #( matnr = ls_raw-matnr charg = lcl_help=>swap_punct( ls_raw-charg ) ) TO lt_key.
      CONTINUE.
    ENDIF.
    lv_norm  = lcl_help=>norm_batch( ls_raw-charg ).
    lv_strip = lcl_help=>strip_batch( ls_raw-charg ).
    APPEND VALUE #( matnr = ls_raw-matnr charg = lv_norm ) TO lt_key.
    IF lv_strip <> lv_norm.
      APPEND VALUE #( matnr = ls_raw-matnr charg = lv_strip ) TO lt_key.
    ENDIF.
  ENDLOOP.
  IF lt_key IS INITIAL.
    RETURN.
  ENDIF.
  SORT lt_key BY matnr charg.
  DELETE ADJACENT DUPLICATES FROM lt_key COMPARING matnr charg.

* batches of the source plant: material + plant + batch
  SELECT matnr, charg FROM mcha
    FOR ALL ENTRIES IN @lt_key
    WHERE matnr = @lt_key-matnr
      AND werks = @p_wsrc
      AND charg = @lt_key-charg
    INTO CORRESPONDING FIELDS OF TABLE @lt_mcha.

  LOOP AT gt_input_raw ASSIGNING FIELD-SYMBOL(<ls_raw>) WHERE charg IS NOT INITIAL AND bad = abap_false.
*   batch of the file, kept for the log; the file is never changed
    <ls_raw>-charg_file = <ls_raw>-charg.

*   --- batch with "," or "." -------------------------------- [v1.35]
    IF <ls_raw>-charg CA ',.'.
      lv_alt = lcl_help=>swap_punct( <ls_raw>-charg ).
      READ TABLE lt_mcha TRANSPORTING NO FIELDS
           WITH TABLE KEY matnr = <ls_raw>-matnr charg = <ls_raw>-charg.
      lv_orig = xsdbool( sy-subrc = 0 ).
      READ TABLE lt_mcha TRANSPORTING NO FIELDS
           WITH TABLE KEY matnr = <ls_raw>-matnr charg = lv_alt.
      lv_altok = xsdbool( sy-subrc = 0 ).
      IF lv_orig = abap_true.
*       the original wins; both exist: possible duplicate batches
        IF lv_altok = abap_true.
          CLEAR ls_out.
          ls_out-matnr      = <ls_raw>-matnr.
          ls_out-charg      = <ls_raw>-charg.
          ls_out-charg_file = <ls_raw>-charg_file.
          ls_out-bwtar      = <ls_raw>-bwtar.
          ls_out-status     = gc_st_warn.
          ls_out-message    = |Batches { <ls_raw>-charg } and { lv_alt } both exist for material | &&
                              |{ <ls_raw>-matnr ALPHA = OUT } in plant { p_wsrc } - { <ls_raw>-charg } | &&
                              |(as in the file) used; check for duplicate batches|.
          PERFORM f_add_log USING gc_msgid '063' 'W' CHANGING ls_out.
        ENDIF.
      ELSEIF lv_altok = abap_true.
*       found with the punctuation swapped: the SAP batch is used
        <ls_raw>-charg = lv_alt.
        <ls_raw>-punct = abap_true.
      ELSE.
*       neither exists: the line fails
        <ls_raw>-bad   = abap_true.
        <ls_raw>-badno = '062'.
        <ls_raw>-badtx = |Batch not found: { <ls_raw>-charg } (as in the file) and { lv_alt } | &&
                         |(punctuation swapped) do not exist for material | &&
                         |{ <ls_raw>-matnr ALPHA = OUT } in plant { p_wsrc }|.
        INSERT VALUE gty_badkey( matnr = <ls_raw>-matnr charg = <ls_raw>-charg )
               INTO TABLE gt_badkey.
      ENDIF.
      CONTINUE.
    ENDIF.

*   --- other batches: leading zeros ------------------------- [v1.10]
    lv_norm  = lcl_help=>norm_batch( <ls_raw>-charg ).
    lv_strip = lcl_help=>strip_batch( <ls_raw>-charg ).
    READ TABLE lt_mcha TRANSPORTING NO FIELDS
         WITH TABLE KEY matnr = <ls_raw>-matnr charg = lv_norm.
    IF sy-subrc = 0.
      <ls_raw>-charg = lv_norm.
      CONTINUE.
    ENDIF.
    READ TABLE lt_mcha TRANSPORTING NO FIELDS
         WITH TABLE KEY matnr = <ls_raw>-matnr charg = lv_strip.
    IF sy-subrc = 0.
      <ls_raw>-charg = lv_strip.
    ELSE.
      <ls_raw>-charg = lv_norm.
    ENDIF.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_NORMALISE_BATCH                              [v0.2 - 10]
*&      The requirement is a blank batch for a non-batch-managed
*&      material. Files produced outside SAP often carry a placeholder
*&      instead (NO_BATCH and the like), and such a value would make the
*&      file key differ from the stock key: the line would be blocked
*&      with ZPTP_SPLIT_VAL 006 and the stock reported as inconsistent with
*&      ZPTP_SPLIT_VAL 010, for every non-batch-managed material.
*&      Two safeguards: the placeholder list handled in F_PARSE_LINES,
*&      and here any batch value carried by a material that is not
*&      batch-managed according to MARC-XCHPF. One warning row per run
*&      records how many lines were normalised, and each affected record
*&      carries the information in its message.
*&---------------------------------------------------------------------*
FORM f_normalise_batch.

  DATA: ls_raw TYPE gty_input_raw,
        ls_mrc TYPE gty_marc,
        ls_out TYPE gty_out,
        lv_cnt TYPE i.

  LOOP AT gt_input_raw INTO ls_raw.

*   already reduced to blank by the placeholder list
    IF ls_raw-charg IS INITIAL.
      IF ls_raw-norm = abap_true.
        lv_cnt = lv_cnt + 1.
      ENDIF.
      CONTINUE.
    ENDIF.

    READ TABLE gt_marc INTO ls_mrc
         WITH KEY matnr = ls_raw-matnr werks = p_wsrc.
    IF sy-subrc = 0 AND ls_mrc-batchmgd = abap_false.
*     the material is not batch-managed: whatever the file carries in
*     the batch column is not a batch
      CLEAR ls_raw-charg.
      ls_raw-norm = abap_true.
      MODIFY gt_input_raw FROM ls_raw.
      lv_cnt = lv_cnt + 1.
    ENDIF.
  ENDLOOP.

  IF lv_cnt > 0.
    CLEAR ls_out.
    ls_out-status  = gc_st_warn.
    ls_out-message = |{ lv_cnt } input line(s): batch column normalised to blank | &&
                     |(placeholder value, or material not batch-managed)|.
    PERFORM f_add_log USING gc_msgid '012' 'W' CHANGING ls_out.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_VALIDATE_LINES                             [v0.3-16, 19]
*&      Line-level checks that must run before the aggregation, since a
*&      blocked line is left out of the quantity reconciliation:
*&      - the unit of the file must be the base unit of the material
*&        (a blank unit is read as the base unit);
*&      - with split valuation a batch carries ONE valuation type
*&        (MCHA-BWTAR). A Material + Batch split over several valuation
*&        types in the file cannot be posted: every line of that batch
*&        is rejected, and HBM corrects the file (one valuation type per
*&        batch, or new batch numbers).
*&---------------------------------------------------------------------*
FORM f_validate_lines.

  DATA: ls_raw   TYPE gty_input_raw,
        ls_mrc   TYPE gty_marc,
        lt_vt    TYPE gtt_errkey,          " MATNR + CHARG + BWTAR, unique
        ls_vt    TYPE gty_errkey,
        lt_multi TYPE gtt_badkey,
        ls_key   TYPE gty_badkey.

* --- unit of measure = base unit -----------------------------------
  LOOP AT gt_input_raw INTO ls_raw WHERE bad = abap_false.
    READ TABLE gt_marc INTO ls_mrc
         WITH TABLE KEY matnr = ls_raw-matnr werks = p_wsrc.
    CHECK sy-subrc = 0.               " not extended: reported later
    IF ls_raw-meins IS INITIAL.
      ls_raw-meins = ls_mrc-meins.
      MODIFY gt_input_raw FROM ls_raw.
    ELSEIF ls_raw-meins <> ls_mrc-meins.
      ls_raw-bad   = abap_true.
      ls_raw-badno = '018'.
      ls_raw-badtx = |Unit { ls_raw-meins } differs from base unit { ls_mrc-meins } | &&
                     |of material { ls_raw-matnr } - give the quantity in the base unit|.
      MODIFY gt_input_raw FROM ls_raw.
      INSERT VALUE gty_badkey( matnr = ls_raw-matnr charg = ls_raw-charg )
             INTO TABLE gt_badkey.
    ENDIF.
  ENDLOOP.

* --- one valuation type per batch ------------------------------------
* Zero-quantity lines move nothing and do not count as a valuation type.
  LOOP AT gt_input_raw INTO ls_raw WHERE bad = abap_false AND charg IS NOT INITIAL
                                     AND menge <> 0.
    INSERT VALUE gty_errkey( matnr = ls_raw-matnr
                            charg = ls_raw-charg
                            bwtar = ls_raw-bwtar ) INTO TABLE lt_vt.
  ENDLOOP.

* lt_vt is sorted by MATNR, CHARG, BWTAR: a second row for the same
* MATNR + CHARG means a second valuation type
  CLEAR ls_key.
  LOOP AT lt_vt INTO ls_vt.
    IF ls_vt-matnr = ls_key-matnr AND ls_vt-charg = ls_key-charg.
      INSERT ls_key INTO TABLE lt_multi.
    ELSE.
      ls_key-matnr = ls_vt-matnr.
      ls_key-charg = ls_vt-charg.
    ENDIF.
  ENDLOOP.

  IF lt_multi IS INITIAL.
    RETURN.
  ENDIF.

  LOOP AT gt_input_raw INTO ls_raw WHERE bad = abap_false AND charg IS NOT INITIAL.
    READ TABLE lt_multi TRANSPORTING NO FIELDS
         WITH TABLE KEY matnr = ls_raw-matnr charg = ls_raw-charg.
    CHECK sy-subrc = 0.
    ls_raw-bad   = abap_true.
    ls_raw-badno = '016'.
    ls_raw-badtx = |Batch { ls_raw-charg } of material { ls_raw-matnr } is split over | &&
                   |several valuation types in the input file; a batch carries one | &&
                   |valuation type - batch rejected|.
    MODIFY gt_input_raw FROM ls_raw.
    INSERT VALUE gty_badkey( matnr = ls_raw-matnr charg = ls_raw-charg )
           INTO TABLE gt_badkey.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_AGGREGATE_INPUT   (sum per MATNR + CHARG)
*&---------------------------------------------------------------------*
FORM f_aggregate_input.
  DATA: ls_raw TYPE gty_input_raw,
        ls_sum TYPE gty_input_sum.
  LOOP AT gt_input_raw INTO ls_raw.
    CHECK ls_raw-bad = abap_false.        " blocked line, not reconciled
    READ TABLE gt_input_sum INTO ls_sum
         WITH KEY matnr = ls_raw-matnr charg = ls_raw-charg.
    IF sy-subrc = 0.
      ls_sum-menge = ls_sum-menge + ls_raw-menge.
      MODIFY TABLE gt_input_sum FROM ls_sum.
    ELSE.
      CLEAR ls_sum.
      ls_sum-matnr = ls_raw-matnr.
      ls_sum-charg = ls_raw-charg.
      ls_sum-menge = ls_raw-menge.
      ls_sum-meins = ls_raw-meins.
      INSERT ls_sum INTO TABLE gt_input_sum.
    ENDIF.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_READ_SAP_STOCK                      [v0.2 - 1, v0.9, v1.0]
*&      Source-plant stock, batch-managed -> MCHB, non-batch -> MARD.
*&      Kept twice: aggregated per MATNR+CHARG (MENGE = stock compared with
*&      the file, MFREE = stock moved by the transfer mode), and per
*&      MATNR+CHARG+LGORT with the stock moved by the transfer mode, for
*&      the allocation of the issuing storage locations (F_MOVE_QTY).
*&---------------------------------------------------------------------*
FORM f_read_sap_stock.

  DATA: ls_stk   TYPE gty_stock,
        ls_loc   TYPE gty_stock_loc,
        lv_scope TYPE menge_d,
        lv_move  TYPE menge_d,                                  " [v1.0]
        lv_nochg TYPE charg_d,                                  " blank batch, typed
        lv_noxch TYPE xchpf,                                    " not batch-managed, typed
        lv_left  TYPE menge_d.                                  " QI held by lots [v1.1]

  IF gv_xfer = gc_xfer_qi.
    PERFORM f_read_qi_lots.
  ENDIF.

* --- batch-managed materials: MCHB (CLABS / CSPEM / CINSM) per LGORT --
  SELECT matnr, werks, lgort, charg, clabs, cspem, cinsm
    INTO TABLE @DATA(lt_mchb)
    FROM mchb
    WHERE werks =  @p_wsrc
      AND matnr IN @s_matnr
      AND charg IN @s_charg
      AND ( clabs > 0 OR cspem > 0 OR cinsm > 0 ).             " [v0.9]

  LOOP AT lt_mchb INTO DATA(ls_mchb).
    READ TABLE gt_marc INTO DATA(ls_marc)
         WITH KEY matnr = ls_mchb-matnr werks = p_wsrc.
    CHECK sy-subrc = 0 AND ls_marc-batchmgd = abap_true   " batch mats only
                      AND ls_marc-mtart IN s_mtart.
    PERFORM f_move_qty USING ls_mchb-matnr ls_mchb-charg ls_mchb-lgort
                             ls_mchb-clabs ls_mchb-cspem ls_mchb-cinsm
                       CHANGING lv_move lv_scope.
    IF gv_xfer = gc_xfer_qi AND ls_mchb-cinsm > lv_move.            " [v1.1]
      lv_left = ls_mchb-cinsm - lv_move.
      PERFORM f_log_lot_left USING ls_mchb-matnr ls_mchb-charg ls_mchb-lgort
                                   lv_left ls_marc-meins gc_xchpf.
    ENDIF.
    CHECK lv_scope > 0.

*   per storage location: the stock of the transfer mode, what is moved
    IF lv_move > 0.
      CLEAR ls_loc.
      ls_loc-matnr = ls_mchb-matnr.
      ls_loc-charg = ls_mchb-charg.
      ls_loc-lgort = ls_mchb-lgort.
      ls_loc-menge = lv_move.
      ls_loc-remng = lv_move.
      ls_loc-meins = ls_marc-meins.
      INSERT ls_loc INTO TABLE gt_stock_loc.
    ENDIF.

*   aggregated: stock of the selected scope, and its unrestricted part
    READ TABLE gt_stock INTO ls_stk
         WITH KEY matnr = ls_mchb-matnr charg = ls_mchb-charg.
    IF sy-subrc = 0.
      ls_stk-menge = ls_stk-menge + lv_scope.
      ls_stk-mfree = ls_stk-mfree + lv_move.
      MODIFY TABLE gt_stock FROM ls_stk.
    ELSE.
      CLEAR ls_stk.
      ls_stk-matnr = ls_mchb-matnr.
      ls_stk-charg = ls_mchb-charg.
      ls_stk-werks = ls_mchb-werks.
      ls_stk-xchpf = gc_xchpf.
      ls_stk-menge = lv_scope.
      ls_stk-mfree = lv_move.
      ls_stk-meins = ls_marc-meins.
      INSERT ls_stk INTO TABLE gt_stock.
    ENDIF.
  ENDLOOP.

* --- non-batch materials: MARD (LABST / SPEME / INSME) per LGORT -----
  SELECT matnr, werks, lgort, labst, speme, insme
    INTO TABLE @DATA(lt_mard)
    FROM mard
    WHERE werks =  @p_wsrc
      AND matnr IN @s_matnr
      AND ( labst > 0 OR speme > 0 OR insme > 0 ).             " [v0.9]

  LOOP AT lt_mard INTO DATA(ls_mard).
    READ TABLE gt_marc INTO ls_marc
         WITH KEY matnr = ls_mard-matnr werks = p_wsrc.
    CHECK sy-subrc = 0 AND ls_marc-batchmgd = abap_false  " non-batch only
                      AND ls_marc-mtart IN s_mtart.
    PERFORM f_move_qty USING ls_mard-matnr lv_nochg ls_mard-lgort
                             ls_mard-labst ls_mard-speme ls_mard-insme
                       CHANGING lv_move lv_scope.
    IF gv_xfer = gc_xfer_qi AND ls_mard-insme > lv_move.            " [v1.1]
      lv_left = ls_mard-insme - lv_move.
      PERFORM f_log_lot_left USING ls_mard-matnr lv_nochg ls_mard-lgort
                                   lv_left ls_marc-meins lv_noxch.
    ENDIF.
    CHECK lv_scope > 0.

    IF lv_move > 0.
      CLEAR ls_loc.
      ls_loc-matnr = ls_mard-matnr.
      ls_loc-charg = space.
      ls_loc-lgort = ls_mard-lgort.
      ls_loc-menge = lv_move.
      ls_loc-remng = lv_move.
      ls_loc-meins = ls_marc-meins.
      INSERT ls_loc INTO TABLE gt_stock_loc.
    ENDIF.

    READ TABLE gt_stock INTO ls_stk
         WITH KEY matnr = ls_mard-matnr charg = space.
    IF sy-subrc = 0.
      ls_stk-menge = ls_stk-menge + lv_scope.
      ls_stk-mfree = ls_stk-mfree + lv_move.
      MODIFY TABLE gt_stock FROM ls_stk.
    ELSE.
      CLEAR ls_stk.
      ls_stk-matnr = ls_mard-matnr.
      ls_stk-charg = space.
      ls_stk-werks = ls_mard-werks.
      ls_stk-xchpf = space.
      ls_stk-menge = lv_scope.
      ls_stk-mfree = lv_move.
      ls_stk-meins = ls_marc-meins.
      INSERT ls_stk INTO TABLE gt_stock.
    ENDIF.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_ALLOCATE_LGORT                                [v0.2 - 1]
*&      Distributes the quantity of one input line over the issuing
*&      storage locations that still hold unallocated unrestricted
*&      stock, largest remaining first. The remaining pool is shared by
*&      all the valuation-type lines of the same material / batch, so
*&      the same quantity is never issued twice.
*&      Allocation rule to be confirmed by the business: largest-first
*&      (current) or pro rata.
*&---------------------------------------------------------------------*
FORM f_allocate_lgort USING iv_matnr TYPE matnr
                            iv_charg TYPE charg_d
                            iv_menge TYPE menge_d
                      CHANGING ct_alloc TYPE gtt_alloc
                               cv_ok    TYPE abap_bool
                               cv_avail TYPE menge_d.

  DATA: lt_cand TYPE STANDARD TABLE OF gty_stock_loc,
        ls_loc  TYPE gty_stock_loc,
        ls_all  TYPE gty_alloc,
        lv_rest TYPE menge_d,
        lv_take TYPE menge_d.

  CLEAR: ct_alloc, cv_ok, cv_avail.
  lv_rest = iv_menge.

  LOOP AT gt_stock_loc INTO ls_loc
       WHERE matnr = iv_matnr AND charg = iv_charg.
    cv_avail = cv_avail + ls_loc-remng.
    IF ls_loc-remng > 0.
      APPEND ls_loc TO lt_cand.
    ENDIF.
  ENDLOOP.

  IF lt_cand IS INITIAL.
    cv_ok = abap_false.
    RETURN.
  ENDIF.

  SORT lt_cand BY remng DESCENDING lgort ASCENDING.

  LOOP AT lt_cand INTO ls_loc.
    IF lv_rest <= 0. EXIT. ENDIF.
    lv_take = COND menge_d( WHEN ls_loc-remng >= lv_rest THEN lv_rest
                                                         ELSE ls_loc-remng ).
    CLEAR ls_all.
    ls_all-lgort = ls_loc-lgort.
    ls_all-menge = lv_take.
    APPEND ls_all TO ct_alloc.
    lv_rest = lv_rest - lv_take.
  ENDLOOP.

  IF lv_rest > 0.
    CLEAR ct_alloc.                    " partial issue is not acceptable
    cv_ok = abap_false.
  ELSE.
    cv_ok = abap_true.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_CONSUME_ALLOC
*&      iv_sign = -1 consume the allocated quantities, +1 give them back
*&      (posting failed, the stock is still available for another line).
*&---------------------------------------------------------------------*
FORM f_consume_alloc USING it_alloc TYPE gtt_alloc
                           iv_matnr TYPE matnr
                           iv_charg TYPE charg_d
                           iv_sign  TYPE i.
  DATA: ls_all TYPE gty_alloc,
        ls_loc TYPE gty_stock_loc.
  LOOP AT it_alloc INTO ls_all.
    READ TABLE gt_stock_loc INTO ls_loc
         WITH KEY matnr = iv_matnr charg = iv_charg lgort = ls_all-lgort.
    CHECK sy-subrc = 0.
    ls_loc-remng = ls_loc-remng + ( iv_sign * ls_all-menge ).
    MODIFY TABLE gt_stock_loc FROM ls_loc.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_LOAD_PREV_ERRORS   (restart error-only lines, sec.6)
*&      Keep only input lines that errored in the latest prior attempt.
*&---------------------------------------------------------------------*
FORM f_load_prev_errors.

  DATA: lv_prevseq TYPE numc3.

  lv_prevseq = gv_run_seq - 1.
  IF lv_prevseq < 1.
    RETURN.                          " no prior attempt
  ENDIF.

* SELECT DISTINCT: the same MATNR/CHARG/BWTAR may appear on several rows
* of the previous sequence (one per issuing storage location), and
* GT_ERRKEY has a unique key.                                 [v0.2 - 4]
  SELECT DISTINCT matnr, charg, bwtar INTO TABLE @gt_errkey
    FROM zptp_mov_exec
    WHERE run_id  = @gv_run_id
      AND run_seq = @lv_prevseq
      AND status  = @gc_st_err.

* Status I records cannot be reprocessed this way: they are by
* definition absent from the input file and carry no valuation type.
* Warn the user, who must complete the file and start a full run.
  SELECT COUNT( * ) INTO @DATA(lv_inc)
    FROM zptp_mov_exec
    WHERE run_id  = @gv_run_id
      AND run_seq = @lv_prevseq
      AND status  = @gc_st_incons.
  IF lv_inc > 0.
    MESSAGE |{ lv_inc } inconsistent record(s) (status I) in sequence { lv_prevseq } | &&
            |are not reprocessed: complete the input file and run without | &&
            |'Reprocess error lines only'| TYPE 'I'.
  ENDIF.

  IF gt_errkey IS INITIAL.
    MESSAGE 'No error lines to reprocess for this RUN_ID' TYPE 'I'.
    CLEAR gt_input_raw.              " nothing to do
    RETURN.
  ENDIF.

* keep only raw lines that match a previous error key
  DATA lt_keep TYPE gtt_input_raw.
  LOOP AT gt_input_raw INTO DATA(ls_raw).
    READ TABLE gt_errkey TRANSPORTING NO FIELDS
         WITH KEY matnr = ls_raw-matnr
                  charg = ls_raw-charg
                  bwtar = ls_raw-bwtar.
    IF sy-subrc = 0.
      APPEND ls_raw TO lt_keep.
    ENDIF.
  ENDLOOP.
  gt_input_raw = lt_keep.
* rebuild aggregation on the reduced set
  CLEAR gt_input_sum.
  PERFORM f_aggregate_input.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_FORCE_QTY                                       [v1.12]
*&      P_FQTY, option 1, transfer modes 1 - 3: the quantity of every
*&      usable file line is replaced by the stock of its material + batch
*&      that the transfer mode moves in the source plant (GT_STOCK-MFREE,
*&      all storage locations). Several lines for one material + batch:
*&      the first one with a quantity in the file (else the first one)
*&      carries the stock, the others get 0. No stock: 0 (status Z later).
*&      The file quantity is kept in MFILE; a changed quantity gets a
*&      warning (ZPTP_SPLIT_VAL 060). The file totals are rebuilt, so the
*&      quantity check (3.5) compares the forced quantities.
*&---------------------------------------------------------------------*
FORM f_force_qty.
  TYPES: BEGIN OF lty_pick,
           matnr TYPE matnr,
           charg TYPE charg_d,
           tabix TYPE sy-tabix,     " line carrying the stock
           qty   TYPE abap_bool,    " that line has a quantity in the file
         END OF lty_pick.
  DATA: lt_pick TYPE SORTED TABLE OF lty_pick WITH UNIQUE KEY matnr charg,
        ls_stk  TYPE gty_stock,
        lv_text TYPE bapi_msg.

  CHECK p_fqty = abap_true AND p_split = abap_true AND gv_xfer <> gc_xfer_prj.

* line carrying the stock, per material + batch
  LOOP AT gt_input_raw INTO DATA(ls_raw) WHERE bad = abap_false.
    DATA(lv_tabix) = sy-tabix.
    READ TABLE lt_pick ASSIGNING FIELD-SYMBOL(<ls_pick>)
         WITH TABLE KEY matnr = ls_raw-matnr charg = ls_raw-charg.
    IF sy-subrc <> 0.
      INSERT VALUE lty_pick( matnr = ls_raw-matnr charg = ls_raw-charg tabix = lv_tabix
                             qty = xsdbool( ls_raw-menge <> 0 ) ) INTO TABLE lt_pick.
    ELSEIF <ls_pick>-qty = abap_false AND ls_raw-menge <> 0.
      <ls_pick>-tabix = lv_tabix.
      <ls_pick>-qty   = abap_true.
    ENDIF.
  ENDLOOP.

  LOOP AT gt_input_raw ASSIGNING FIELD-SYMBOL(<ls_raw>) WHERE bad = abap_false.
    lv_tabix = sy-tabix.
    READ TABLE lt_pick INTO DATA(ls_pick)
         WITH TABLE KEY matnr = <ls_raw>-matnr charg = <ls_raw>-charg.
    <ls_raw>-frc   = abap_true.
    <ls_raw>-mfile = <ls_raw>-menge.
    CLEAR lv_text.
    IF ls_pick-tabix = lv_tabix.
      CLEAR ls_stk.
      READ TABLE gt_stock INTO ls_stk
           WITH TABLE KEY matnr = <ls_raw>-matnr charg = <ls_raw>-charg.
      <ls_raw>-menge = ls_stk-mfree.
      IF <ls_raw>-menge <> <ls_raw>-mfile.
        lv_text = |Quantity forced to the { gv_move_txt } of plant { p_wsrc }: | &&
                  |{ <ls_raw>-menge } { <ls_raw>-meins } (file { <ls_raw>-mfile })|.
      ENDIF.
    ELSE.
      <ls_raw>-menge = 0.
      IF <ls_raw>-mfile <> 0.
        lv_text = |Quantity forced to 0: the { gv_move_txt } of plant { p_wsrc } is | &&
                  |carried by another line of the same batch (file { <ls_raw>-mfile })|.
      ENDIF.
    ENDIF.
    IF lv_text IS NOT INITIAL.
      IF <ls_raw>-warn IS INITIAL.
        <ls_raw>-warn   = lv_text.
        <ls_raw>-warnno = '060'.
      ELSE.
        <ls_raw>-warn = |{ <ls_raw>-warn }; { lv_text }|.
      ENDIF.
    ENDIF.
  ENDLOOP.

* file totals on the forced quantities (quantity check 3.5)
  CLEAR gt_input_sum.
  PERFORM f_aggregate_input.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_CHECK_SAP_NOT_IN_FILE   (3.2 case 2)        [v1.6]
*&      SAP stock not present in the file: added as a line of its own,
*&      posted with the SAP stock and a warning (see the header).
*&      Valuation type (v1.38) of a batch-managed material:
*&        - not split-valuated in the target plant: none;
*&        - split-valuated, batch already in the target plant with a
*&          valuation type: that one (no batch to create);
*&        - split-valuated otherwise: F_DETERMINE_VALTYPE
*&          (ZPTP_301_VALTYPE); several entries (064) or none (058):
*&          the line is an error, the batch is not created.
*&      Non-batch material: as in v1.6 (valuation type of the file for the
*&      material when unique, else the first one in the target plant).
*&      Every line added has stock of the transfer mode (> 0) in the
*&      source plant.
*&---------------------------------------------------------------------*
FORM f_check_sap_not_in_file.
* v1.6: stock of a material + batch missing from the file is added as a
* line of its own, posted with the SAP quantity and a warning, instead
* of the former I / X statuses.
  TYPES: BEGIN OF lty_fvt,
           matnr TYPE matnr,
           bwtar TYPE bwtar_d,
         END OF lty_fvt,
         BEGIN OF lty_tbat,                   " batch in the target plant [v1.38]
           matnr TYPE matnr,
           charg TYPE charg_d,
           bwtar TYPE bwtar_d,
         END OF lty_tbat.
  DATA: ls_stk  TYPE gty_stock,
        ls_out  TYPE gty_out,
        ls_raw  TYPE gty_input_raw,
        ls_mrc  TYPE gty_marc,
        lt_fvt  TYPE SORTED TABLE OF lty_fvt WITH UNIQUE KEY matnr bwtar,
        lt_cand TYPE STANDARD TABLE OF gty_stock WITH DEFAULT KEY,      " [v1.38]
        lt_key  TYPE gtt_badkey,                                        " [v1.38]
        lt_tbat TYPE SORTED TABLE OF lty_tbat WITH UNIQUE KEY matnr charg, " [v1.38]
        lv_nvt  TYPE i,
        lv_vt   TYPE bwtar_d,
        lv_rule TYPE string,
        lv_bat  TYPE abap_bool,
        lv_ok   TYPE abap_bool,
        lv_no   TYPE symsgno,
        lv_msg  TYPE bapi_msg,
        lv_info TYPE bapi_msg.

* valuation types the file gives per material (usable lines only)
  LOOP AT gt_input_raw INTO ls_raw WHERE bad = abap_false AND bwtar IS NOT INITIAL.
    INSERT VALUE lty_fvt( matnr = ls_raw-matnr bwtar = ls_raw-bwtar ) INTO TABLE lt_fvt.
  ENDLOOP.

* --- candidates: SAP stock of the transfer mode, no line in the file --
  LOOP AT gt_stock INTO ls_stk.
    READ TABLE gt_input_sum TRANSPORTING NO FIELDS
         WITH KEY matnr = ls_stk-matnr charg = ls_stk-charg.
    IF sy-subrc = 0.
      CONTINUE.                      " present in file -> handled elsewhere
    ENDIF.

*   the material is already reported through its refused NO_BATCH
*   declaration; do not raise a second, confusing message [v0.2 - 11]
    READ TABLE gt_badmat TRANSPORTING NO FIELDS
         WITH KEY table_line = ls_stk-matnr.
    IF sy-subrc = 0.
      CONTINUE.
    ENDIF.

*   same for a Material + Batch blocked by a line-level check [v0.3-16]
    READ TABLE gt_badkey TRANSPORTING NO FIELDS
         WITH TABLE KEY matnr = ls_stk-matnr charg = ls_stk-charg.
    IF sy-subrc = 0.
      CONTINUE.
    ENDIF.

*   nothing of the stock type moved by this run: nothing to post
    IF ls_stk-mfree <= 0.
      CLEAR ls_out.
      ls_out-matnr   = ls_stk-matnr.
      ls_out-charg   = ls_stk-charg.
      ls_out-xchpf   = ls_stk-xchpf.
      ls_out-qty_sap = ls_stk-menge.
      ls_out-meins   = ls_stk-meins.
      ls_out-status  = gc_st_skip.
      ls_out-message = |SAP stock not in input file, but no { gv_move_txt } to move - not processed|.
      PERFORM f_add_log USING gc_msgid '011' 'W' CHANGING ls_out.
      CONTINUE.
    ENDIF.

    APPEND ls_stk TO lt_cand.
*   batch of a material split-valuated in the target plant  [v1.38]
    IF ls_stk-xchpf = gc_xchpf AND ls_stk-charg IS NOT INITIAL
       AND lcl_help=>is_split_valuated( iv_matnr = ls_stk-matnr iv_bwkey = p_wdst ) = abap_true.
      INSERT VALUE gty_badkey( matnr = ls_stk-matnr charg = ls_stk-charg ) INTO TABLE lt_key.
    ENDIF.
  ENDLOOP.

* --- data for the valuation type of these batches          [v1.38]
  IF lt_key IS NOT INITIAL.
    SELECT matnr, charg, bwtar FROM mcha
      FOR ALL ENTRIES IN @lt_key
      WHERE matnr = @lt_key-matnr
        AND werks = @p_wdst
        AND charg = @lt_key-charg
      INTO CORRESPONDING FIELDS OF TABLE @lt_tbat.
*   batches already in the target plant with a valuation type need none
    LOOP AT lt_tbat INTO DATA(ls_tbat) WHERE bwtar IS NOT INITIAL.
      DELETE TABLE lt_key WITH TABLE KEY matnr = ls_tbat-matnr charg = ls_tbat-charg.
    ENDLOOP.
    IF lt_key IS NOT INITIAL.
      PERFORM f_read_valtype_rules.
      PERFORM f_read_first_moves USING lt_key.
    ENDIF.
  ENDIF.

* --- one line per candidate ---------------------------------------------
  LOOP AT lt_cand INTO ls_stk.
    CLEAR: lv_vt, lv_rule, lv_nvt, lv_ok, lv_no, lv_msg, lv_info.
    CLEAR ls_raw.
    ls_raw-matnr = ls_stk-matnr.
    ls_raw-charg = ls_stk-charg.
    ls_raw-menge = ls_stk-mfree.               " stock of the transfer mode
    ls_raw-meins = ls_stk-meins.
    ls_raw-auto  = abap_true.
    lv_bat = xsdbool( ls_stk-xchpf = gc_xchpf AND ls_stk-charg IS NOT INITIAL ).

    IF lv_bat = abap_true.
*     batch-managed: rules 1 / 2 of v1.38
      IF lcl_help=>is_split_valuated( iv_matnr = ls_stk-matnr iv_bwkey = p_wdst ) = abap_false.
        lv_rule = |no valuation type, material not split-valuated in plant { p_wdst }|.
      ELSE.
        READ TABLE lt_tbat INTO ls_tbat
             WITH TABLE KEY matnr = ls_stk-matnr charg = ls_stk-charg.
        IF sy-subrc = 0 AND ls_tbat-bwtar IS NOT INITIAL.
          lv_vt   = ls_tbat-bwtar.
          lv_rule = |valuation type { lv_vt } of batch { ls_stk-charg } in plant { p_wdst }|.
        ELSE.
          CLEAR ls_mrc.
          READ TABLE gt_marc INTO ls_mrc
               WITH TABLE KEY matnr = ls_stk-matnr werks = p_wsrc.
          PERFORM f_determine_valtype USING ls_stk-matnr ls_stk-charg ls_mrc-mtart
                                      CHANGING lv_vt lv_ok lv_no lv_msg lv_info.
          IF lv_ok = abap_true.
            lv_rule = |valuation type { lv_vt } of { lv_info }|.
          ELSE.
*           several entries (064) or none (058): error, batch not created
            ls_raw-bad   = abap_true.
            ls_raw-badno = lv_no.
*           (MSGTX is 200 characters: the context comes last)
            ls_raw-badtx = |{ lv_msg } (no line in the file)|.
          ENDIF.
        ENDIF.
      ENDIF.
    ELSE.
*     not batch-managed: valuation type of the file for this material,
*     when unique, else the first one in the target plant (v1.6)
      LOOP AT lt_fvt INTO DATA(ls_fvt) WHERE matnr = ls_stk-matnr.
        lv_nvt = lv_nvt + 1.
        lv_vt  = ls_fvt-bwtar.
      ENDLOOP.
      IF lv_nvt = 1.
        lv_rule = |valuation type { lv_vt } of the other batches of the material in the file|.
      ELSE.
        lv_vt = lcl_help=>first_bwtar( iv_matnr = ls_stk-matnr iv_bwkey = p_wdst ).
        IF lv_vt IS NOT INITIAL.
          lv_rule = |first valuation type { lv_vt } of the material in plant { p_wdst }|.
        ENDIF.
      ENDIF.
      IF lv_vt IS INITIAL.
        IF lcl_help=>is_split_valuated( iv_matnr = ls_stk-matnr iv_bwkey = p_wdst ) = abap_true.
*         split-valuated in the target plant but no valuation type known
          ls_raw-bad   = abap_true.
          ls_raw-badno = '010'.
          ls_raw-badtx = |Batch not in the input file, SAP stock { ls_stk-mfree } { ls_stk-meins } | &&
                         |- no valuation type found in plant { p_wdst }: not posted|.
        ELSE.
          lv_rule = |no valuation type, material not split-valuated in plant { p_wdst }|.
        ENDIF.
      ENDIF.
    ENDIF.

    ls_raw-bwtar = lv_vt.
    IF ls_raw-bad = abap_false.
      ls_raw-warn   = |Batch not in the input file - posted with the SAP stock { ls_stk-mfree } | &&
                      |{ ls_stk-meins } ({ gv_move_txt }), { lv_rule }|.
      ls_raw-warnno = '010'.
    ENDIF.
    APPEND ls_raw TO gt_input_raw.

*   the quantity check (3.5) compares with the stock read: it passes
    INSERT VALUE gty_input_sum( matnr = ls_stk-matnr charg = ls_stk-charg
                                menge = ls_stk-menge meins = ls_stk-meins )
           INTO TABLE gt_input_sum.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_PREPARE_NONSPLIT                                [v0.7]
*&      Option 2 - non split valuation materials. The input file is read
*&      only to learn which materials it carries (GT_FILE_MATNR). Every
*&      other material with unrestricted stock in the source plant gets
*&      one line in GT_INPUT_RAW carrying its whole stock per Material +
*&      Batch, with no valuation type: F_PROCESS_LINES then allocates the
*&      storage locations, creates the missing batch and posts the 301
*&      exactly as for option 1. A line failing a check of this option is
*&      flagged BAD and logged by F_PROCESS_LINES.
*&      Checks: the material is extended to the target plant, batch
*&      management is the same in both plants, and the material is NOT
*&      split-valuated in the target plant (no valuation type is needed).
*&      v1.39: P_NOFIL - no file is read, nothing is excluded; the
*&      selection screen restricts the run (F_CHECK_NOFILE). Also used
*&      to move stock back from 8Q01 to 8P01 (plants swapped).
*&---------------------------------------------------------------------*
FORM f_prepare_nonsplit.

  DATA: ls_stk  TYPE gty_stock,
        ls_raw  TYPE gty_input_raw,
        ls_src  TYPE gty_marc,
        ls_dst  TYPE gty_marc,
        lt_prev TYPE gtt_badkey,
        lv_prev TYPE numc3.

* P_NOFIL: no file, nothing excluded                          [v1.39]
  IF p_nofil = abap_false.
    PERFORM f_read_input CHANGING gt_input_raw.
    IF gt_file_matnr IS INITIAL.
*     an empty file would send every material of the plant
      PERFORM f_save_logs.                   " keep the rejected lines
      MESSAGE 'No usable line in the input file - see the log for rejected lines' TYPE 'E'.
    ENDIF.
  ENDIF.
  CLEAR gt_input_raw.                        " the file lines do not drive option 2

  PERFORM f_read_marc.
  PERFORM f_read_sap_stock.

* restart of error lines only: keep the Material + Batch in error in the
* previous sequence
  IF p_reprc = abap_true.
    lv_prev = gv_run_seq - 1.
    IF lv_prev >= 1.
      SELECT DISTINCT matnr, charg INTO TABLE @lt_prev
        FROM zptp_mov_exec
        WHERE run_id  = @gv_run_id
          AND run_seq = @lv_prev
          AND status  = @gc_st_err.
    ENDIF.
    IF lt_prev IS INITIAL.
      MESSAGE 'No error lines to reprocess for this RUN_ID' TYPE 'I'.
      RETURN.
    ENDIF.
  ENDIF.

* candidates: batches with unrestricted stock, plus (P_ZBAT) the batches
* of the source plant without unrestricted stock          [v0.8]
  DATA lt_cand TYPE gtt_stock.
  lt_cand = gt_stock.
  IF p_zbat = abap_true.
    SELECT matnr, charg FROM mcha INTO TABLE @DATA(lt_mcha)
      WHERE werks =  @p_wsrc
        AND matnr IN @s_matnr
        AND charg IN @s_charg
        AND lvorm =  @space.
    LOOP AT lt_mcha INTO DATA(ls_mcha).
      READ TABLE gt_marc INTO ls_src
           WITH TABLE KEY matnr = ls_mcha-matnr werks = p_wsrc.
      CHECK sy-subrc = 0 AND ls_src-batchmgd = abap_true AND ls_src-mtart IN s_mtart.
      CLEAR ls_stk.
      ls_stk-matnr = ls_mcha-matnr.
      ls_stk-charg = ls_mcha-charg.
      ls_stk-werks = p_wsrc.
      ls_stk-xchpf = gc_xchpf.
      ls_stk-meins = ls_src-meins.
      INSERT ls_stk INTO TABLE lt_cand.      " duplicate (stock exists): ignored
    ENDLOOP.
  ENDIF.

  LOOP AT lt_cand INTO ls_stk.

*   materials of the file belong to option 1
    READ TABLE gt_file_matnr TRANSPORTING NO FIELDS
         WITH TABLE KEY table_line = ls_stk-matnr.
    IF sy-subrc = 0.
      CONTINUE.
    ENDIF.

    IF p_reprc = abap_true.
      READ TABLE lt_prev TRANSPORTING NO FIELDS
           WITH TABLE KEY matnr = ls_stk-matnr charg = ls_stk-charg.
      IF sy-subrc <> 0.
        CONTINUE.
      ENDIF.
    ENDIF.

    CLEAR ls_raw.
    ls_raw-matnr = ls_stk-matnr.
    ls_raw-charg = ls_stk-charg.
    ls_raw-menge = ls_stk-mfree.              " whole stock of the transfer mode (0 for P_ZBAT
                                              " batches and for stock held only in other categories)
    ls_raw-meins = ls_stk-meins.              " base unit

    READ TABLE gt_marc INTO ls_src
         WITH TABLE KEY matnr = ls_stk-matnr werks = p_wsrc.
    READ TABLE gt_marc INTO ls_dst
         WITH TABLE KEY matnr = ls_stk-matnr werks = p_wdst.
    IF sy-subrc <> 0.
      ls_raw-bad   = abap_true.
      ls_raw-badno = '014'.
      ls_raw-badtx = |Material { ls_stk-matnr } is not extended to plant { p_wdst }|.
    ELSEIF ls_src-batchmgd <> ls_dst-batchmgd.
      ls_raw-bad   = abap_true.
      ls_raw-badno = '026'.
      ls_raw-badtx = |Material { ls_stk-matnr }: batch management differs between plant | &&
                     |{ p_wsrc } ({ ls_src-batchmgd }) and plant { p_wdst } ({ ls_dst-batchmgd })|.
    ELSEIF lcl_help=>is_split_valuated( iv_matnr = ls_stk-matnr
                                        iv_bwkey = p_wdst ) = abap_true
        OR lcl_help=>is_segment_created( iv_matnr = ls_stk-matnr
                                         iv_bwkey = p_wdst ) = abap_true.
      ls_raw-bad   = abap_true.
      ls_raw-badno = '025'.
      ls_raw-badtx = |Material { ls_stk-matnr } is managed with split valuation in plant | &&
                     |{ p_wdst } - not eligible for the non split valuation option|.
    ENDIF.

    APPEND ls_raw TO gt_input_raw.
  ENDLOOP.

  IF gt_input_raw IS INITIAL.
    IF p_nofil = abap_true.                                     " [v1.39]
      MESSAGE |No { gv_move_txt } to move in plant { p_wsrc } for the selection| TYPE 'I'.
    ELSE.
      MESSAGE 'No material to process: every material with stock is in the input file' TYPE 'I'.
    ENDIF.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_CHECK_ALREADY_POSTED                            [v1.8]
*&      For every line, a real 301 already posted for the same material +
*&      batch and the same source / target plants in an earlier run
*&      (ZPTP_MOV_EXEC, status S, not a simulation). When found, the line
*&      is kept and gets a warning with the latest RUN_ID, date and
*&      material document (ZPTP_SPLIT_VAL 057).
*&---------------------------------------------------------------------*
FORM f_check_already_posted.
  TYPES: BEGIN OF lty_key,
           matnr TYPE matnr,
           charg TYPE charg_d,
         END OF lty_key.
  DATA: lt_key  TYPE SORTED TABLE OF lty_key WITH UNIQUE KEY matnr charg,
        lv_text TYPE bapi_msg.

  LOOP AT gt_input_raw INTO DATA(ls_raw).
    INSERT VALUE lty_key( matnr = ls_raw-matnr charg = ls_raw-charg ) INTO TABLE lt_key.
  ENDLOOP.
  IF lt_key IS INITIAL.
    RETURN.
  ENDIF.

  SELECT matnr, charg, run_id, run_seq, mblnr, mjahr, erdat
    FROM zptp_mov_exec
    FOR ALL ENTRIES IN @lt_key
    WHERE matnr     = @lt_key-matnr
      AND charg     = @lt_key-charg
      AND werks_src = @p_wsrc
      AND werks_dst = @p_wdst
      AND status    = @gc_st_ok
      AND testrun   = @space
      AND bwart     = @gc_mov_type
      AND mblnr     <> @space
    INTO TABLE @DATA(lt_done).
  IF lt_done IS INITIAL.
    RETURN.
  ENDIF.
* latest posting first
  SORT lt_done BY matnr charg erdat DESCENDING run_id DESCENDING run_seq DESCENDING.

  LOOP AT gt_input_raw ASSIGNING FIELD-SYMBOL(<ls_raw>).
    READ TABLE lt_done INTO DATA(ls_done)
         WITH KEY matnr = <ls_raw>-matnr charg = <ls_raw>-charg BINARY SEARCH.
    CHECK sy-subrc = 0.
*   an earlier sequence of this same run is "earlier" too, except the
*   rows this run itself is writing
    CHECK NOT ( ls_done-run_id = gv_run_id AND ls_done-run_seq = gv_run_seq ).
    lv_text = |Batch already transferred: RUN_ID { ls_done-run_id } seq { ls_done-run_seq } | &&
              |on { ls_done-erdat DATE = USER }, material document { ls_done-mblnr }/{ ls_done-mjahr }|.
    IF <ls_raw>-warn IS INITIAL.
      <ls_raw>-warn   = lv_text.
      <ls_raw>-warnno = '057'.
    ELSE.
      <ls_raw>-warn = |{ <ls_raw>-warn }; { lv_text }|.
    ENDIF.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_APPLY_MAX_MATERIALS                             [v1.4]
*&      P_MAXMT > 0: keeps the lines of the first P_MAXMT materials of
*&      GT_INPUT_RAW. With a RUN_ID entered, lines already posted under
*&      that RUN_ID (301, status S, real run) are left out first, so that
*&      the same file run again with the same RUN_ID goes on with the
*&      next materials. The quantity check and the reconciliation are not
*&      affected: they already ran on the whole file.
*&---------------------------------------------------------------------*
FORM f_apply_max_materials.
  TYPES: BEGIN OF lty_key,
           matnr TYPE matnr,
           charg TYPE charg_d,
           bwtar TYPE bwtar_d,
         END OF lty_key.
  DATA: lt_posted TYPE SORTED TABLE OF lty_key WITH UNIQUE KEY matnr charg bwtar,
        lt_mat    TYPE gtt_matnr,              " materials processed in this run
        lt_rest   TYPE gtt_matnr,              " materials left for a next run
        lt_keep   TYPE gtt_input_raw,
        ls_raw    TYPE gty_input_raw,
        ls_out    TYPE gty_out,
        lv_posted TYPE i,
        lv_rest   TYPE i.

  IF p_maxmt <= 0.
    RETURN.
  ENDIF.

* lines already posted under this RUN_ID (previous runs of the file)
  IF p_runid IS NOT INITIAL.
    SELECT DISTINCT matnr, charg, bwtar FROM zptp_mov_exec
      INTO CORRESPONDING FIELDS OF TABLE @lt_posted
      WHERE run_id  = @gv_run_id
        AND status  = @gc_st_ok
        AND testrun = @space
        AND bwart   = @gc_mov_type.
  ENDIF.

  LOOP AT gt_input_raw INTO ls_raw.
    READ TABLE lt_posted TRANSPORTING NO FIELDS
         WITH TABLE KEY matnr = ls_raw-matnr charg = ls_raw-charg bwtar = ls_raw-bwtar.
    IF sy-subrc = 0.
      lv_posted = lv_posted + 1.
      CONTINUE.
    ENDIF.
    READ TABLE lt_mat TRANSPORTING NO FIELDS WITH TABLE KEY table_line = ls_raw-matnr.
    IF sy-subrc <> 0.
      IF lines( lt_mat ) >= p_maxmt.
        INSERT ls_raw-matnr INTO TABLE lt_rest.
        lv_rest = lv_rest + 1.
        CONTINUE.
      ENDIF.
      INSERT ls_raw-matnr INTO TABLE lt_mat.
    ENDIF.
    APPEND ls_raw TO lt_keep.
  ENDLOOP.
  gt_input_raw = lt_keep.

  ls_out-status  = gc_st_warn.
  ls_out-message = |Maximum { p_maxmt } materials: { lines( lt_mat ) } material(s) processed, | &&
                   |{ lines( lt_rest ) } material(s) ({ lv_rest } line(s)) left for a next run| &&
                   |{ COND string( WHEN lv_posted > 0
                                   THEN |, { lv_posted } line(s) already posted under RUN_ID { gv_run_id } skipped| ) }| &&
                   |{ COND string( WHEN lines( lt_rest ) > 0 AND p_runid IS INITIAL
                                   THEN ` - run again with this RUN_ID to go on` ) }|.
  PERFORM f_add_log USING gc_msgid '056' 'W' CHANGING ls_out.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_PROCESS_LINES   (3.2 - 3.6 per input line)
*&---------------------------------------------------------------------*
FORM f_process_lines.
  DATA ls_raw TYPE gty_input_raw.

* online mode: the lines are listed, each one is posted from the ALV
*                                                              [v1.13]
  IF p_onl = abap_true.
    PERFORM f_online_list.
    RETURN.
  ENDIF.

  CLEAR gt_done.
  LOOP AT gt_input_raw INTO ls_raw.
    gv_cur_line = sy-tabix.
    PERFORM f_process_line USING ls_raw.
  ENDLOOP.
  CLEAR gv_cur_line.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_PROCESS_LINE                                    [v1.13]
*&      Checks and posts one input line (options 1 and 2): the body of
*&      the former F_PROCESS_LINES loop, called for every line in
*&      background mode and for the selected line in online mode.
*&---------------------------------------------------------------------*
FORM f_process_line USING is_raw TYPE gty_input_raw.

  DATA: ls_raw   TYPE gty_input_raw,
        ls_stk   TYPE gty_stock,
        ls_sum   TYPE gty_input_sum,
        ls_out   TYPE gty_out,
        lt_alloc TYPE gtt_alloc,
        ls_alloc TYPE gty_alloc,
        lv_avail TYPE menge_d,
        lv_aok   TYPE abap_bool,
        lv_vtchk TYPE abap_bool,                        " valuation type check active [v1.40]
        lv_found TYPE abap_bool,
        lv_mblnr TYPE mblnr,
        lv_mjahr TYPE mjahr,
        lv_msg   TYPE bapi_msg,
        lv_id    TYPE symsgid,
        lv_no    TYPE symsgno,
        lv_ty    TYPE symsgty,
        lv_split TYPE abap_bool,
        lv_vt    TYPE bwtar_d,
        lv_cerr  TYPE abap_bool,
        lv_cmsg  TYPE bapi_msg,
        lv_lgmis TYPE lgort_d,                          " [v0.4-27]
        lv_nomap TYPE lgort_d,                          " [v0.6-41]
        lv_zdone TYPE abap_bool,                        " [v0.8]
        lv_part  TYPE abap_bool,                        " last movement failed [v1.0]
        lt_steps TYPE gtt_step,                         " movements of modes 2 / 3 [v1.1]
        ls_step  TYPE gty_step.

* memorised batch-extension result per MATNR + CHARG          [v0.2 - 6]
  DATA: ls_done TYPE gty_done.

* valuation type check (3.3) unless P_NOVT                   [v1.40]
  lv_vtchk = xsdbool( gv_run_mode = gc_mode_full ).

  ls_raw = is_raw.

  CLEAR: ls_out, lt_alloc, lv_mblnr, lv_mjahr, lv_msg, lv_id, lv_no, lv_ty,
         lv_avail, lv_aok, lv_found, lv_split, lv_vt, lv_cerr, lv_cmsg, lv_zdone.
  ls_out-matnr     = ls_raw-matnr.
  ls_out-charg     = ls_raw-charg.
  ls_out-charg_file = ls_raw-charg_file.                        " [v1.35]
  ls_out-punct_sub = ls_raw-punct.                              " [v1.35]
  ls_out-bwtar     = ls_raw-bwtar.
*   forced quantity: the file quantity stays visible            [v1.12]
  ls_out-qty_input = COND #( WHEN ls_raw-frc = abap_true THEN ls_raw-mfile
                                                         ELSE ls_raw-menge ).
  ls_out-meins     = ls_raw-meins.
  ls_out-normbat   = ls_raw-norm.
  ls_out-autowarn  = ls_raw-warn.                             " [v1.6]
  ls_out-autono    = ls_raw-warnno.                           " [v1.8]

*   --- NO_BATCH declaration contradicted by the material master -----
  IF ls_raw-bad = abap_true.
    ls_out-status  = gc_st_err.
    ls_out-message = ls_raw-badtx.
    PERFORM f_add_log USING gc_msgid ls_raw-badno 'E' CHANGING ls_out.
    RETURN.
  ENDIF.

*   batch flag + SAP stock for this material/batch
  READ TABLE gt_stock INTO ls_stk
       WITH KEY matnr = ls_raw-matnr charg = ls_raw-charg.
  IF sy-subrc = 0.
    lv_found       = abap_true.
    ls_out-xchpf   = ls_stk-xchpf.
    ls_out-qty_sap = ls_stk-menge.
  ENDIF.

*   --- Zero-quantity rule (3.5): no movement ------------------------
  IF ls_raw-menge = 0.
*     P_ZBAT: create the batch in the target plant, no movement [v0.8]
    IF p_zbat = abap_true.
      PERFORM f_zero_batch USING ls_raw lv_vtchk
                           CHANGING ls_out gt_done lv_zdone.
      IF lv_zdone = abap_true.
        RETURN.
      ENDIF.
    ENDIF.
    ls_out-status  = gc_st_zero.
    ls_out-message = COND #( WHEN p_nonspl = abap_true
                             THEN |No { gv_move_txt } to move - no movement created|
                             WHEN ls_raw-frc = abap_true                       " [v1.12]
                             THEN |No { gv_move_txt } of plant { p_wsrc } for this line | &&
                                  |(quantity forced) - no movement created|
                             ELSE 'Zero quantity in input file - no movement created' ).
    PERFORM f_add_log_loc USING gc_msgid '002' 'W' ls_raw-matnr ls_raw-charg
                          CHANGING ls_out.
    RETURN.
  ENDIF.

*   --- No unrestricted stock at all for this material/batch ---------
*   Reported explicitly instead of a misleading quantity mismatch and
*   applied in both modes: without stock there is nothing to issue.
  IF lv_found = abap_false.
    ls_out-status  = gc_st_err.
    ls_out-message = |No { gv_scope_txt } in plant { p_wsrc } for material | &&
                     |{ ls_raw-matnr } batch { ls_raw-charg }|.
    PERFORM f_add_log USING gc_msgid '006' 'E' CHANGING ls_out.
    RETURN.
  ENDIF.

*   ===== checks of option 1 (v1.40: each one deactivated by its own
*   checkbox, no more Full / Direct mode) =====
  IF p_split = abap_true.

*     3.3 valuation-type segment must exist in target plant (a line
*     added from SAP stock without valuation type is not split) [v1.6];
*     P_NOVT deactivates it                                   [v1.40]
    IF lv_vtchk = abap_true AND
       NOT ( ls_raw-auto = abap_true AND ls_raw-bwtar IS INITIAL ) AND
       lcl_help=>is_segment_created( iv_matnr = ls_raw-matnr
                                     iv_bwkey = p_wdst
                                     iv_bwtar = ls_raw-bwtar ) = abap_false.
      ls_out-status  = gc_st_err.
      ls_out-message = |Valuation type { ls_raw-bwtar } not created in target plant { p_wdst }|.
      PERFORM f_add_log_loc USING gc_msgid '003' 'E' ls_raw-matnr ls_raw-charg
                            CHANGING ls_out.
      RETURN.
    ENDIF.

*     3.5 quantity validation: file total = SAP stock of the selected
*     scope (unrestricted by default); P_NOQTY deactivates it  [v0.9]
    READ TABLE gt_input_sum INTO ls_sum
         WITH KEY matnr = ls_raw-matnr charg = ls_raw-charg.
    ls_out-variance = ls_sum-menge - ls_out-qty_sap.   " MENGE_D keeps the 3 decimals
    IF p_noqty = abap_true.
      CLEAR ls_out-variance.
    ELSEIF ls_out-variance <> 0.
      ls_out-status  = gc_st_err.
      ls_out-message = |Quantity mismatch: file { ls_sum-menge } vs SAP { ls_out-qty_sap } ({ gv_scope_txt }, var { ls_out-variance })|.
      PERFORM f_add_log_loc USING gc_msgid '004' 'E' ls_raw-matnr ls_raw-charg
                            CHANGING ls_out.
      RETURN.
    ENDIF.
  ENDIF.

*   --- Target valuation type                               [v0.3-18]
*   Posted only when the material is split-valuated in the target plant.
*   The 3.3 check guarantees it; with P_NOVT (check deactivated) a
*   material without split valuation is posted without valuation type.
  lv_split = lcl_help=>is_split_valuated( iv_matnr = ls_raw-matnr
                                          iv_bwkey = p_wdst ).
  lv_vt = COND #( WHEN lv_split = abap_true THEN ls_raw-bwtar ELSE space ).

*   --- 3.6a Allocation of the issuing storage locations --------------
*   Runs before batch creation, so no batch is created in the target
*   plant for a line that cannot be posted.                 [v0.4-27]
  PERFORM f_allocate_lgort USING ls_raw-matnr ls_raw-charg ls_raw-menge
                           CHANGING lt_alloc lv_aok lv_avail.
  IF lv_aok = abap_false.
    ls_out-status  = gc_st_err.
    ls_out-message = |Cannot allocate { ls_raw-menge } { ls_raw-meins } to storage | &&
                     |locations of plant { p_wsrc }: { lv_avail } still available|.
    PERFORM f_add_log_loc USING gc_msgid '005' 'E' ls_raw-matnr ls_raw-charg
                          CHANGING ls_out.
    RETURN.
  ENDIF.

*   --- 3.6a' Receiving storage locations ----------------------------
*   Each issuing storage location is mapped to its receiving location
*   through ZPTP_SLOC_MAP, which must exist in the target plant.
*                                                       [v0.4-27, v0.6-41]
  CLEAR: lv_lgmis, lv_nomap.
  LOOP AT lt_alloc ASSIGNING FIELD-SYMBOL(<ls_alloc>).
    READ TABLE gt_sloc_map INTO DATA(ls_map)
         WITH TABLE KEY lgort_src = <ls_alloc>-lgort.
    IF sy-subrc <> 0.
      lv_nomap = <ls_alloc>-lgort.
      EXIT.
    ENDIF.
    <ls_alloc>-lgort_dst = ls_map-lgort_dst.
    READ TABLE gt_lgort_dst TRANSPORTING NO FIELDS
         WITH TABLE KEY table_line = <ls_alloc>-lgort_dst.
    IF sy-subrc <> 0.
      lv_lgmis = <ls_alloc>-lgort_dst.
      ls_out-lgort_src = <ls_alloc>-lgort.
      EXIT.
    ENDIF.
  ENDLOOP.
  IF lv_nomap IS NOT INITIAL.
    ls_out-status    = gc_st_err.
    ls_out-lgort_src = lv_nomap.
    ls_out-message   = |No mapping for storage location { lv_nomap } of plant | &&
                       |{ p_wsrc } to plant { p_wdst } in ZPTP_SLOC_MAP - line not transferred|.
    PERFORM f_add_log USING gc_msgid '024' 'E' CHANGING ls_out.
    RETURN.
  ENDIF.
  IF lv_lgmis IS NOT INITIAL.
    ls_out-status    = gc_st_err.
    ls_out-lgort_dst = lv_lgmis.
    ls_out-message   = |Storage location { lv_lgmis } (mapped from { ls_out-lgort_src }) | &&
                       |does not exist in plant { p_wdst } - line not transferred|.
    PERFORM f_add_log USING gc_msgid '023' 'E' CHANGING ls_out.
    RETURN.
  ENDIF.
  PERFORM f_consume_alloc USING lt_alloc ls_raw-matnr ls_raw-charg gc_take.

*   Write the rows pending so far before any BAPI call: a ROLLBACK WORK
*   after a failed BAPI must not discard them.              [v0.3-20]
  PERFORM f_flush_logs CHANGING lv_cerr lv_cmsg.
  CLEAR: lv_cerr, lv_cmsg.

*   --- 3.4 Batch creation in target plant (batch-managed only) -------
*   No batch is created for a line declaring NO_BATCH: the material is
*   not batch-managed in either plant.                     [v0.2 - 11]
  IF ls_out-xchpf = gc_xchpf AND ls_raw-charg IS NOT INITIAL
                             AND ls_raw-nobat = abap_false.
    READ TABLE gt_done INTO ls_done
         WITH KEY matnr = ls_raw-matnr charg = ls_raw-charg.
    IF sy-subrc <> 0.
      CLEAR ls_done.
      ls_done-matnr = ls_raw-matnr.
      ls_done-charg = ls_raw-charg.
      PERFORM f_extend_batch USING ls_raw-matnr ls_raw-charg lv_vt
                             CHANGING ls_done-ok  ls_done-msg
                                      ls_done-id  ls_done-no ls_done-ty.
      INSERT ls_done INTO TABLE gt_done.
    ENDIF.
    IF ls_done-ok = abap_false.
      ls_out-status  = gc_st_err.
      ls_out-message = |Batch extension failed - transfer skipped. { ls_done-msg }|.
*       one log row per issuing / receiving storage location, as for a
*       posting, so that the ALV shows the target location
      LOOP AT lt_alloc INTO ls_alloc.
        ls_out-lgort_src  = ls_alloc-lgort.
        ls_out-lgort_dst  = ls_alloc-lgort_dst.
        ls_out-menge_post = ls_alloc-menge.
        PERFORM f_add_log USING ls_done-id ls_done-no ls_done-ty CHANGING ls_out.
      ENDLOOP.
*       the allocated stock is available again for another line [v0.4-27]
      PERFORM f_consume_alloc USING lt_alloc ls_raw-matnr ls_raw-charg gc_back.
      RETURN.
    ENDIF.
  ENDIF.

*   --- 3.6b Post 301 (one document, one item per issuing LGORT) ------
*   Modes 2 / 3: 343 or 321, 301, then 344 or 322              [v1.0]
  CLEAR: lv_part, lt_steps.
  IF gv_xfer = gc_xfer_unr.
    PERFORM f_post_301 USING ls_raw lt_alloc lv_vt
                       CHANGING lv_mblnr lv_mjahr lv_msg lv_id lv_no lv_ty.
  ELSE.
    PERFORM f_post_chain USING ls_raw lt_alloc lv_vt
                         CHANGING lv_mblnr lv_mjahr lv_msg lv_id lv_no lv_ty lv_part
                                  lt_steps.
  ENDIF.

  IF lv_mblnr IS NOT INITIAL.
    ls_out-status = COND #( WHEN p_test = abap_true THEN gc_st_test
                            WHEN lv_part = abap_true THEN gc_st_warn
                                                    ELSE gc_st_ok ).
    ls_out-mblnr  = lv_mblnr.
    ls_out-mjahr  = lv_mjahr.
    ls_out-message = COND #( WHEN gv_xfer <> gc_xfer_unr
                             THEN lv_msg
                             WHEN p_test = abap_true
                             THEN 'Simulation OK - posting checked (TESTRUN), no document'
                             ELSE |Material document { lv_mblnr }/{ lv_mjahr }| ).
    IF lv_split = abap_false AND ls_raw-bwtar IS NOT INITIAL.
      ls_out-message = |{ ls_out-message } - no valuation type: material not | &&
                       |split-valuated in plant { p_wdst }|.
    ENDIF.
  ELSE.
    ls_out-status  = gc_st_err.
    ls_out-message = lv_msg.
*     posting failed: the stock is available again for another line
    PERFORM f_consume_alloc USING lt_alloc ls_raw-matnr ls_raw-charg gc_back.
  ENDIF.

*   one log row per issuing storage location; modes 2 / 3: one row per
*   movement and storage location, each with its own document [v1.1]
  IF gv_xfer = gc_xfer_unr OR lt_steps IS INITIAL.
    LOOP AT lt_alloc INTO ls_alloc.
      ls_out-lgort_src  = ls_alloc-lgort.
      ls_out-lgort_dst  = ls_alloc-lgort_dst.  " from ZPTP_SLOC_MAP    [v0.6-41]
      ls_out-menge_post = ls_alloc-menge.
      PERFORM f_add_log USING lv_id lv_no lv_ty CHANGING ls_out.
    ENDLOOP.
  ELSE.
    LOOP AT lt_steps INTO ls_step.
      ls_out-bwart   = ls_step-bwart.
      ls_out-status  = ls_step-status.
      ls_out-mblnr   = ls_step-mblnr.
      ls_out-mjahr   = ls_step-mjahr.
      ls_out-message = ls_step-message.
      IF ls_step-bwart = gc_mov_type AND lv_split = abap_false
                                     AND ls_raw-bwtar IS NOT INITIAL.
        ls_out-message = |{ ls_out-message } - no valuation type: material not | &&
                         |split-valuated in plant { p_wdst }|.
      ENDIF.
      LOOP AT lt_alloc INTO ls_alloc.
        ls_out-lgort_src  = ls_alloc-lgort.
        ls_out-lgort_dst  = ls_alloc-lgort_dst.
        ls_out-menge_post = ls_alloc-menge.
        PERFORM f_add_log USING ls_step-msgid ls_step-msgno ls_step-msgty
                          CHANGING ls_out.
      ENDLOOP.
    ENDLOOP.
  ENDIF.

*   Commit: the posting (update task) and its log rows in one LUW, so a
*   posted document can never lack its log.                 [v0.3-20]
  PERFORM f_flush_logs CHANGING lv_cerr lv_cmsg.

*   The update task can still fail after the commit: the document does
*   not exist, and the log says so. Modes 2 / 3 committed each document
*   already: this commit only carries the log rows.          [v1.0]
  IF lv_cerr = abap_true AND p_test = abap_false AND lv_mblnr IS NOT INITIAL
     AND gv_xfer = gc_xfer_unr.
    DATA(lv_utxt) = CONV natxt( |Update failed after commit - document | &&
                                |{ lv_mblnr } not posted. { lv_cmsg }| ).
    UPDATE zptp_mov_exec
       SET status = @gc_st_err, msgty = 'E', msgid = @gc_msgid,
           msgno  = '022', msgtx = @lv_utxt
     WHERE run_id  = @gv_run_id
       AND run_seq = @gv_run_seq
       AND mblnr   = @lv_mblnr
       AND mjahr   = @lv_mjahr.
    COMMIT WORK.
    LOOP AT gt_out ASSIGNING FIELD-SYMBOL(<ls_upd>)
         WHERE mblnr = lv_mblnr AND mjahr = lv_mjahr.
      <ls_upd>-status  = gc_st_err.
      <ls_upd>-msgty   = 'E'.
      <ls_upd>-msgid   = gc_msgid.
      <ls_upd>-msgno   = '022'.
      <ls_upd>-message = lv_utxt.
    ENDLOOP.
    PERFORM f_consume_alloc USING lt_alloc ls_raw-matnr ls_raw-charg gc_back.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_READ_VALTYPE_RULES                       [v1.9, v1.38]
*&      Data of F_DETERMINE_VALTYPE, read once per run:
*&        - fiscal year variant of the company code of the target plant
*&          (T001W-BWKEY -> T001K-BUKRS -> T001-PERIV);
*&        - fallback fiscal year = fiscal year of the posting date
*&          P_BUDAT (GV_GJAHR_BUD);
*&        - active ZPTP_301_VALTYPE entries of the target plant, every
*&          material type and fiscal year (v1.38: no generic entry with
*&          blank plant or material type any more).
*&      Called by F_INIT in mode 4, by F_CHECK_SAP_NOT_IN_FILE (option 1)
*&      when a batch needs it.
*&---------------------------------------------------------------------*
FORM f_read_valtype_rules.

  IF gv_vt_read = abap_true.
    RETURN.
  ENDIF.
  CLEAR: gt_vtrule, gt_fy, gv_periv, gv_gjahr_bud.

  SELECT SINGLE bwkey FROM t001w INTO @DATA(lv_bwkey)
    WHERE werks = @p_wdst.
  SELECT SINGLE bukrs FROM t001k INTO @DATA(lv_bukrs)
    WHERE bwkey = @lv_bwkey.
  IF sy-subrc <> 0.
    MESSAGE |No company code for valuation area { lv_bwkey } of plant { p_wdst } (T001K)| TYPE 'E'.
  ENDIF.
  SELECT SINGLE periv FROM t001 INTO @gv_periv
    WHERE bukrs = @lv_bukrs.
  IF sy-subrc <> 0 OR gv_periv IS INITIAL.
    MESSAGE |No fiscal year variant for company code { lv_bukrs } (T001-PERIV)| TYPE 'E'.
  ENDIF.

  PERFORM f_fiscal_year USING p_budat CHANGING gv_gjahr_bud.
  IF gv_gjahr_bud IS INITIAL.
    MESSAGE |Fiscal year of the posting date { p_budat DATE = USER } cannot be determined | &&
            |(fiscal year variant { gv_periv })| TYPE 'E'.
  ENDIF.

  SELECT mtart, gjahr, bwtar FROM zptp_301_valtype
    WHERE werks  = @p_wdst
      AND active = @abap_true
    INTO CORRESPONDING FIELDS OF TABLE @gt_vtrule.
  IF gt_vtrule IS INITIAL.
*   not blocking: batches of the target plant that already carry a
*   valuation type, and materials not split-valuated, need no entry
    DATA(lv_txt) = |No active entry in ZPTP_301_VALTYPE for plant { p_wdst }: only batches | &&
                   |that already have a valuation type in { p_wdst }, or of materials not | &&
                   |split-valuated there, can be transferred without a line in the file|.
    WRITE: / lv_txt COLOR COL_NEGATIVE.
  ENDIF.
  gv_vt_read = abap_true.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_READ_FIRST_MOVES                                [v1.38]
*&      First posting date of each batch of IT_KEY in the source plant,
*&      into GT_FIRST (added to what is there): MATDOC, material document
*&      items only (RECORD_TYPE MDOC), reversal movements
*&      (REVERSAL_MOVEMENT) and the movements they reversed (CANCELLED)
*&      left out. Material matched on MATBF (material in respect of which
*&      stock is managed, = MCHA-MATNR of the batch), a field of a MATDOC
*&      index (ATC "large table"), as in ZPTP_SPLIT_VAL_BATCH_COPY.
*&---------------------------------------------------------------------*
FORM f_read_first_moves USING it_key TYPE gtt_badkey.
  DATA lt_key TYPE gtt_badkey.

* batches already read are not read again
  LOOP AT it_key INTO DATA(ls_key).
    READ TABLE gt_first TRANSPORTING NO FIELDS
         WITH TABLE KEY matnr = ls_key-matnr charg = ls_key-charg.
    CHECK sy-subrc <> 0.
    INSERT ls_key INTO TABLE lt_key.
  ENDLOOP.
  IF lt_key IS INITIAL.
    RETURN.
  ENDIF.

  SELECT matbf AS matnr, charg, budat FROM matdoc
    FOR ALL ENTRIES IN @lt_key
    WHERE matbf             = @lt_key-matnr
      AND charg             = @lt_key-charg
      AND werks             = @p_wsrc
      AND record_type       = @gc_mdoc
      AND cancelled         = @space
      AND reversal_movement = @space
    INTO TABLE @DATA(lt_mov).
  SORT lt_mov BY matnr charg budat.
  DELETE ADJACENT DUPLICATES FROM lt_mov COMPARING matnr charg.  " earliest date kept
  LOOP AT lt_mov INTO DATA(ls_mov).
    INSERT VALUE gty_first( matnr = ls_mov-matnr charg = ls_mov-charg budat = ls_mov-budat )
           INTO TABLE gt_first.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_FISCAL_YEAR                                     [v1.38]
*&      Fiscal year of a date in the fiscal year variant of the target
*&      plant (GV_PERIV), buffered per date. Blank when it cannot be
*&      determined.
*&---------------------------------------------------------------------*
FORM f_fiscal_year USING    iv_date  TYPE datum
                   CHANGING cv_gjahr TYPE gjahr.
  DATA ls_fy TYPE gty_fy.

  READ TABLE gt_fy INTO ls_fy WITH TABLE KEY datum = iv_date.
  IF sy-subrc <> 0.
    ls_fy-datum = iv_date.
    CALL FUNCTION 'DATE_TO_PERIOD_CONVERT'
      EXPORTING  i_date         = iv_date
                 i_periv        = gv_periv
      IMPORTING  e_gjahr        = ls_fy-gjahr
      EXCEPTIONS input_false    = 1
                 t009_notfound  = 2
                 t009b_notfound = 3
                 OTHERS         = 4.
    IF sy-subrc <> 0.
      CLEAR ls_fy-gjahr.
    ENDIF.
    INSERT ls_fy INTO TABLE gt_fy.
  ENDIF.
  cv_gjahr = ls_fy-gjahr.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_FIND_VTRULE                                     [v1.38]
*&      Active ZPTP_301_VALTYPE entries of the target plant for a
*&      material type and a fiscal year: their number and, when there is
*&      exactly one, its valuation type.
*&---------------------------------------------------------------------*
FORM f_find_vtrule USING    iv_mtart TYPE mtart
                            iv_gjahr TYPE gjahr
                   CHANGING cv_count TYPE i
                            cv_bwtar TYPE bwtar_d.
  CLEAR: cv_count, cv_bwtar.
  LOOP AT gt_vtrule INTO DATA(ls_rule) WHERE mtart = iv_mtart AND gjahr = iv_gjahr.
    cv_count = cv_count + 1.
    cv_bwtar = ls_rule-bwtar.
  ENDLOOP.
  IF cv_count <> 1.
    CLEAR cv_bwtar.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_DETERMINE_VALTYPE                               [v1.38]
*&      Valuation type of a batch of a material split-valuated in the
*&      target plant, from the active ZPTP_301_VALTYPE entries of the
*&      target plant and of the material type (F_READ_VALTYPE_RULES and
*&      F_READ_FIRST_MOVES must have run):
*&        1  reference fiscal year = fiscal year of the first posting
*&           date of the batch in the source plant (GT_FIRST);
*&        2  entry of the reference fiscal year;
*&        3  no movement, or no entry: entry of the fiscal year of the
*&           posting date P_BUDAT;
*&        4  several active entries for the fiscal year read: error 064,
*&           no fallback;
*&        5  no entry in step 2 nor 3: error 058.
*&      CV_OK false: CV_NO / CV_MSG give the error, the batch must not be
*&      created. CV_INFO tells which step gave the valuation type.
*&---------------------------------------------------------------------*
FORM f_determine_valtype USING    iv_matnr TYPE matnr
                                  iv_charg TYPE charg_d
                                  iv_mtart TYPE mtart
                         CHANGING cv_bwtar TYPE bwtar_d
                                  cv_ok    TYPE abap_bool
                                  cv_no    TYPE symsgno
                                  cv_msg   TYPE bapi_msg
                                  cv_info  TYPE bapi_msg.
  DATA: lv_ref   TYPE gjahr,         " reference fiscal year (first movement)
        lv_count TYPE i,
        lv_tried TYPE string,        " fiscal years read, for the messages
        lv_src   TYPE string.

  CLEAR: cv_bwtar, cv_ok, cv_no, cv_msg, cv_info.

* 1 reference fiscal year: first valid movement in the source plant
  READ TABLE gt_first INTO DATA(ls_first)
       WITH TABLE KEY matnr = iv_matnr charg = iv_charg.
  IF sy-subrc = 0.
    PERFORM f_fiscal_year USING ls_first-budat CHANGING lv_ref.
    IF lv_ref IS INITIAL.
      lv_tried = |fiscal year of the first movement { ls_first-budat DATE = USER } not determined|.
    ENDIF.
  ELSE.
    lv_tried = |no valid movement in plant { p_wsrc }|.
  ENDIF.

* 2 primary lookup: reference fiscal year
  IF lv_ref IS NOT INITIAL.
    PERFORM f_find_vtrule USING iv_mtart lv_ref CHANGING lv_count cv_bwtar.
    lv_tried = |{ lv_ref } (first movement { ls_first-budat DATE = USER })|.
    lv_src   = |ZPTP_301_VALTYPE { p_wdst }/{ iv_mtart }/{ lv_ref }, first movement | &&
               |{ ls_first-budat DATE = USER }|.
    IF lv_count > 1.
*     4 several active entries: error, no fallback
      cv_no  = '064'.
      cv_msg = |Several active ZPTP_301_VALTYPE entries: plant { p_wdst }, mat. type | &&
               |{ iv_mtart }, FY { lv_ref }|.
      RETURN.
    ENDIF.
  ENDIF.

* 3 fallback: fiscal year of the posting date
  IF lv_count = 0.
    PERFORM f_find_vtrule USING iv_mtart gv_gjahr_bud CHANGING lv_count cv_bwtar.
*   without reference year, LV_TRIED holds the reason of step 1
    lv_src   = COND #( WHEN lv_ref IS NOT INITIAL
                       THEN |ZPTP_301_VALTYPE { p_wdst }/{ iv_mtart }/{ gv_gjahr_bud } | &&
                            |(posting date), none for { lv_ref }|
                       ELSE |ZPTP_301_VALTYPE { p_wdst }/{ iv_mtart }/{ gv_gjahr_bud } | &&
                            |(posting date), { lv_tried }| ).
    lv_tried = COND #( WHEN lv_ref IS NOT INITIAL
                       THEN |{ lv_tried }, { gv_gjahr_bud } (posting date)|
                       ELSE |{ gv_gjahr_bud } (posting date; { lv_tried })| ).
    IF lv_count > 1.
*     4 several active entries
      cv_no  = '064'.
      cv_msg = |Several active ZPTP_301_VALTYPE entries: plant { p_wdst }, mat. type | &&
               |{ iv_mtart }, FY { gv_gjahr_bud }|.
      CLEAR cv_bwtar.
      RETURN.
    ENDIF.
    IF lv_count = 0.
*     5 no valuation type found
      cv_no  = '058'.
      cv_msg = |No active entry in ZPTP_301_VALTYPE: material { iv_matnr ALPHA = OUT }, | &&
               |batch { iv_charg }, plant { p_wsrc } -> { p_wdst }, material type { iv_mtart }, | &&
               |fiscal years { lv_tried } - batch not created|.
      RETURN.
    ENDIF.
  ENDIF.

* exactly one active entry
  IF cv_bwtar IS INITIAL.
    cv_no  = '058'.
    cv_msg = |Active entry of ZPTP_301_VALTYPE has no valuation type ({ lv_src }) - batch | &&
             |{ iv_charg } not created|.
    RETURN.
  ENDIF.
  cv_info = lv_src.
  cv_ok   = abap_true.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_PREPARE_PROJECT                                 [v1.9]
*&      Transfer mode 4: project stock (special stock Q) of the source
*&      plant, unrestricted (MSPR-PRLAB), batches only, restricted by the
*&      selection screen (material, batch, material type). One line in
*&      GT_INPUT_RAW per material + batch + WBS element carrying the whole
*&      project stock; GT_PRJ_LOC keeps it per storage location.
*&      Reprocess errors: the material + batch in error or warning (not
*&      posted) in the previous sequence of the RUN_ID.
*&---------------------------------------------------------------------*
FORM f_prepare_project.
  TYPES: BEGIN OF lty_sum,
           matnr TYPE matnr,
           charg TYPE charg_d,
           pspnr TYPE ps_psp_pnr,
           menge TYPE menge_d,
         END OF lty_sum.
  DATA: lt_sum  TYPE SORTED TABLE OF lty_sum WITH UNIQUE KEY matnr charg pspnr,
        ls_sum  TYPE lty_sum,
        ls_loc  TYPE gty_prj_loc,
        ls_raw  TYPE gty_input_raw,
        ls_src  TYPE gty_marc,
        lt_prev TYPE gtt_badkey,
        lt_key  TYPE gtt_badkey,           " batches for F_READ_FIRST_MOVES [v1.38]
        lv_prev TYPE numc3.

  CLEAR: gt_input_raw, gt_prj_loc, gt_wbs.

  PERFORM f_read_marc.

* restart: material + batch not posted in the previous sequence
  IF p_reprc = abap_true.
    lv_prev = gv_run_seq - 1.
    IF lv_prev >= 1.
      SELECT DISTINCT matnr, charg INTO TABLE @lt_prev
        FROM zptp_mov_exec
        WHERE run_id  =  @gv_run_id
          AND run_seq =  @lv_prev
          AND status  IN (@gc_st_err, @gc_st_warn)
          AND mblnr   =  @space
          AND matnr   <> @space.
    ENDIF.
    IF lt_prev IS INITIAL.
      MESSAGE 'No error lines to reprocess for this RUN_ID' TYPE 'I'.
      RETURN.
    ENDIF.
  ENDIF.

  SELECT matnr, lgort, charg, pspnr, prlab
    FROM mspr
    INTO TABLE @DATA(lt_mspr)
    WHERE werks =  @p_wsrc
      AND matnr IN @s_matnr
      AND charg IN @s_charg
      AND sobkz =  @gc_sobkz_prj
      AND charg <> @space
      AND prlab >  0.

  LOOP AT lt_mspr INTO DATA(ls_mspr).
    READ TABLE gt_marc INTO ls_src
         WITH TABLE KEY matnr = ls_mspr-matnr werks = p_wsrc.
    CHECK sy-subrc = 0 AND ls_src-mtart IN s_mtart.
    IF p_reprc = abap_true.
      READ TABLE lt_prev TRANSPORTING NO FIELDS
           WITH TABLE KEY matnr = ls_mspr-matnr charg = ls_mspr-charg.
      CHECK sy-subrc = 0.
    ENDIF.

    CLEAR ls_loc.
    ls_loc-matnr = ls_mspr-matnr.
    ls_loc-charg = ls_mspr-charg.
    ls_loc-pspnr = ls_mspr-pspnr.
    ls_loc-lgort = ls_mspr-lgort.
    ls_loc-menge = ls_mspr-prlab.
    COLLECT ls_loc INTO gt_prj_loc.

    CLEAR ls_sum.
    ls_sum-matnr = ls_mspr-matnr.
    ls_sum-charg = ls_mspr-charg.
    ls_sum-pspnr = ls_mspr-pspnr.
    ls_sum-menge = ls_mspr-prlab.
    COLLECT ls_sum INTO lt_sum.
  ENDLOOP.

  IF lt_sum IS INITIAL.
    MESSAGE |No project stock (special stock Q) in plant { p_wsrc } for the selection| TYPE 'I'.
    RETURN.
  ENDIF.

* external key of the WBS elements (BAPI field VAL_WBS_ELEM)
  SELECT pspnr, posid FROM prps
    INTO CORRESPONDING FIELDS OF TABLE @gt_wbs
    FOR ALL ENTRIES IN @lt_sum
    WHERE pspnr = @lt_sum-pspnr.

  LOOP AT lt_sum INTO ls_sum.
    READ TABLE gt_marc INTO ls_src
         WITH TABLE KEY matnr = ls_sum-matnr werks = p_wsrc.
    CLEAR ls_raw.
    ls_raw-matnr = ls_sum-matnr.
    ls_raw-charg = ls_sum-charg.
    ls_raw-pspnr = ls_sum-pspnr.
    ls_raw-menge = ls_sum-menge.
    ls_raw-meins = ls_src-meins.
    APPEND ls_raw TO gt_input_raw.
    IF lcl_help=>is_split_valuated( iv_matnr = ls_sum-matnr iv_bwkey = p_wdst ) = abap_true.
      INSERT VALUE gty_badkey( matnr = ls_sum-matnr charg = ls_sum-charg ) INTO TABLE lt_key.
    ENDIF.
  ENDLOOP.

* first movement of the batches of split-valuated materials, for the
* valuation type (F_PRJ_VALTYPE, online mode too)             [v1.38]
  PERFORM f_read_first_moves USING lt_key.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_PROCESS_PROJECT                                 [v1.9]
*&      Transfer mode 4, per material + batch + WBS element:
*&        1  material extended to and batch-managed in the target plant;
*&        2  valuation type in the target plant (F_PRJ_VALTYPE), once per
*&           material + batch;
*&        3  receiving storage locations (ZPTP_SLOC_MAP, T001L);
*&        4  batch in the target plant: created (F_EXTEND_BATCH, the logic
*&           of ZPTP_SPLIT_VAL_BATCH_COPY) or valuation type set
*&           (F_SET_BATCH_VALTYPE), once per material + batch;
*&        5  301 Q to the same WBS element (F_POST_301_PRJ).
*&      A failing line is logged with status W and skipped.
*&---------------------------------------------------------------------*
FORM f_process_project.
  DATA ls_raw TYPE gty_input_raw.

* online mode: the lines are listed, each one is posted from the ALV
*                                                              [v1.13]
  IF p_onl = abap_true.
    PERFORM f_online_list.
    RETURN.
  ENDIF.

  CLEAR: gt_done, gt_prj_vt.
  LOOP AT gt_input_raw INTO ls_raw.
    gv_cur_line = sy-tabix.
    PERFORM f_process_prj_line USING ls_raw.
  ENDLOOP.
  CLEAR gv_cur_line.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_PROCESS_PRJ_LINE                                [v1.13]
*&      Transfer mode 4, one material + batch + WBS element: the body of
*&      the former F_PROCESS_PROJECT loop (steps 1 - 5 above).
*&---------------------------------------------------------------------*
FORM f_process_prj_line USING is_raw TYPE gty_input_raw.
  DATA: ls_vt    TYPE gty_prj_vt,
        ls_done  TYPE gty_done,
        ls_raw   TYPE gty_input_raw,
        ls_out   TYPE gty_out,
        ls_dst   TYPE gty_marc,
        ls_loc   TYPE gty_prj_loc,
        lt_alloc TYPE gtt_alloc,
        ls_alloc TYPE gty_alloc,
        lv_posid TYPE ps_posid,
        lv_mblnr TYPE mblnr,
        lv_mjahr TYPE mjahr,
        lv_msg   TYPE bapi_msg,
        lv_id    TYPE symsgid,
        lv_no    TYPE symsgno,
        lv_ty    TYPE symsgty,
        lv_cerr  TYPE abap_bool,
        lv_cmsg  TYPE bapi_msg,
        lv_lgmis TYPE lgort_d,
        lv_nomap TYPE lgort_d,
        lv_noid  TYPE symsgid,
        lv_nono  TYPE symsgno.

  ls_raw = is_raw.

  CLEAR: ls_out, lt_alloc, lv_mblnr, lv_mjahr, lv_msg, lv_id, lv_no, lv_ty,
         lv_cerr, lv_cmsg, lv_lgmis, lv_nomap, lv_posid.

  READ TABLE gt_wbs INTO DATA(ls_wbs) WITH TABLE KEY pspnr = ls_raw-pspnr.
  IF sy-subrc = 0.
    lv_posid = ls_wbs-posid.
  ELSE.
    lv_posid = ls_raw-pspnr.
  ENDIF.

  ls_out-matnr     = ls_raw-matnr.
  ls_out-charg     = ls_raw-charg.
  ls_out-xchpf     = gc_xchpf.
  ls_out-qty_input = ls_raw-menge.
  ls_out-qty_sap   = ls_raw-menge.
  ls_out-meins     = ls_raw-meins.
  ls_out-posid     = lv_posid.
  ls_out-autowarn  = ls_raw-warn.
  ls_out-autono    = ls_raw-warnno.

*   every storage location of the project stock is moved
  LOOP AT gt_prj_loc INTO ls_loc
       WHERE matnr = ls_raw-matnr AND charg = ls_raw-charg AND pspnr = ls_raw-pspnr.
    APPEND VALUE gty_alloc( lgort = ls_loc-lgort menge = ls_loc-menge ) TO lt_alloc.
  ENDLOOP.

*   --- 1. material in the target plant -----------------------------
  READ TABLE gt_marc INTO ls_dst
       WITH TABLE KEY matnr = ls_raw-matnr werks = p_wdst.
  IF sy-subrc <> 0.
    ls_out-message = |WBS { lv_posid }: material { ls_raw-matnr } is not extended to plant | &&
                     |{ p_wdst } - line skipped|.
    PERFORM f_prj_skip USING gc_msgid '014' lt_alloc CHANGING ls_out.
    RETURN.
  ENDIF.
  IF ls_dst-batchmgd = abap_false.
    ls_out-message = |WBS { lv_posid }: material { ls_raw-matnr } is not batch-managed in plant | &&
                     |{ p_wdst } - line skipped|.
    PERFORM f_prj_skip USING gc_msgid '026' lt_alloc CHANGING ls_out.
    RETURN.
  ENDIF.

*   --- 2. valuation type in the target plant, once per batch -------
  READ TABLE gt_prj_vt INTO ls_vt WITH TABLE KEY matnr = ls_raw-matnr charg = ls_raw-charg.
  IF sy-subrc <> 0.
    PERFORM f_prj_valtype USING ls_raw-matnr ls_raw-charg ls_dst-mtart
                          CHANGING ls_vt-bwtar ls_vt-act ls_vt-ok ls_vt-id ls_vt-no
                                   ls_vt-msg ls_vt-info.
    ls_vt-matnr = ls_raw-matnr.
    ls_vt-charg = ls_raw-charg.
    INSERT ls_vt INTO TABLE gt_prj_vt.
    IF ls_vt-ok = abap_true AND ls_vt-act IS INITIAL.
      PERFORM f_add_ext_log USING ls_raw-matnr ls_raw-charg gc_st_ok abap_true
                                  'S' lv_noid lv_nono ls_vt-info.
    ENDIF.
  ENDIF.
  ls_out-bwtar = ls_vt-bwtar.
  IF ls_vt-ok = abap_false.
    ls_out-message = |WBS { lv_posid }: { ls_vt-msg } - line skipped|.
*   no single ZPTP_301_VALTYPE entry (058, 064): error        [v1.38]
    IF ls_vt-id = gc_msgid AND ( ls_vt-no = '058' OR ls_vt-no = '064' ).
      PERFORM f_prj_skip_ty USING ls_vt-id ls_vt-no 'E' lt_alloc CHANGING ls_out.
    ELSE.
      PERFORM f_prj_skip USING ls_vt-id ls_vt-no lt_alloc CHANGING ls_out.
    ENDIF.
    RETURN.
  ENDIF.

*   --- 3. receiving storage locations ------------------------------
  LOOP AT lt_alloc ASSIGNING FIELD-SYMBOL(<ls_alloc>).
    READ TABLE gt_sloc_map INTO DATA(ls_map)
         WITH TABLE KEY lgort_src = <ls_alloc>-lgort.
    IF sy-subrc <> 0.
      lv_nomap = <ls_alloc>-lgort.
      EXIT.
    ENDIF.
    <ls_alloc>-lgort_dst = ls_map-lgort_dst.
    READ TABLE gt_lgort_dst TRANSPORTING NO FIELDS
         WITH TABLE KEY table_line = <ls_alloc>-lgort_dst.
    IF sy-subrc <> 0.
      lv_lgmis = <ls_alloc>-lgort_dst.
      EXIT.
    ENDIF.
  ENDLOOP.
  IF lv_nomap IS NOT INITIAL.
    ls_out-message = |WBS { lv_posid }: no mapping for storage location { lv_nomap } of plant | &&
                     |{ p_wsrc } to plant { p_wdst } in ZPTP_SLOC_MAP - line skipped|.
    PERFORM f_prj_skip USING gc_msgid '024' lt_alloc CHANGING ls_out.
    RETURN.
  ENDIF.
  IF lv_lgmis IS NOT INITIAL.
    ls_out-message = |WBS { lv_posid }: storage location { lv_lgmis } does not exist in plant | &&
                     |{ p_wdst } - line skipped|.
    PERFORM f_prj_skip USING gc_msgid '023' lt_alloc CHANGING ls_out.
    RETURN.
  ENDIF.

*   rows pending so far must survive a BAPI rollback
  PERFORM f_flush_logs CHANGING lv_cerr lv_cmsg.
  CLEAR: lv_cerr, lv_cmsg.

*   --- 4. batch in the target plant, once per batch ----------------
  IF ls_vt-act IS NOT INITIAL.
    READ TABLE gt_done INTO ls_done
         WITH KEY matnr = ls_raw-matnr charg = ls_raw-charg.
    IF sy-subrc <> 0.
      CLEAR ls_done.
      ls_done-matnr = ls_raw-matnr.
      ls_done-charg = ls_raw-charg.
      IF ls_vt-act = 'N'.
        PERFORM f_extend_batch USING ls_raw-matnr ls_raw-charg ls_vt-bwtar
                               CHANGING ls_done-ok ls_done-msg
                                        ls_done-id ls_done-no ls_done-ty.
      ELSE.
        PERFORM f_set_batch_valtype USING ls_raw-matnr ls_raw-charg ls_vt-bwtar
                                    CHANGING ls_done-ok ls_done-msg
                                             ls_done-id ls_done-no ls_done-ty.
      ENDIF.
      INSERT ls_done INTO TABLE gt_done.
    ENDIF.
    IF ls_done-ok = abap_false.
      ls_out-message = |WBS { lv_posid }: batch { COND string( WHEN ls_vt-act = 'N'
                                                                THEN `creation` ELSE `update` ) } | &&
                       |failed in plant { p_wdst } - line skipped. { ls_done-msg }|.
      PERFORM f_prj_skip USING ls_done-id ls_done-no lt_alloc CHANGING ls_out.
      RETURN.
    ENDIF.
  ENDIF.

*   --- 5. 301 Q to the same WBS element ----------------------------
  PERFORM f_post_301_prj USING ls_raw lt_alloc ls_vt-bwtar lv_posid
                         CHANGING lv_mblnr lv_mjahr lv_msg lv_id lv_no lv_ty.
  IF lv_mblnr IS INITIAL.
    ls_out-message = |WBS { lv_posid }: 301 Q failed - line skipped. { lv_msg }|.
    PERFORM f_prj_skip USING lv_id lv_no lt_alloc CHANGING ls_out.
    RETURN.
  ENDIF.

  ls_out-status  = COND #( WHEN p_test = abap_true THEN gc_st_test ELSE gc_st_ok ).
  ls_out-mblnr   = lv_mblnr.
  ls_out-mjahr   = lv_mjahr.
  ls_out-message = |WBS { lv_posid }: | &&
                   |{ COND string( WHEN p_test = abap_true
                                   THEN `Simulation OK - 301 Q checked (TESTRUN), no document`
                                   ELSE |Material document { lv_mblnr }/{ lv_mjahr } (301 Q)| ) }| &&
                   |{ COND string( WHEN ls_vt-bwtar IS INITIAL
                                   THEN |, { ls_vt-info }|
                                   ELSE |, valuation type { ls_vt-bwtar } ({ ls_vt-info })| ) }|.
  LOOP AT lt_alloc INTO ls_alloc.
    ls_out-lgort_src  = ls_alloc-lgort.
    ls_out-lgort_dst  = ls_alloc-lgort_dst.
    ls_out-menge_post = ls_alloc-menge.
    PERFORM f_add_log USING lv_id lv_no lv_ty CHANGING ls_out.
  ENDLOOP.

*   the posting and its log rows in one LUW
  PERFORM f_flush_logs CHANGING lv_cerr lv_cmsg.

  IF lv_cerr = abap_true AND p_test = abap_false.
    DATA(lv_utxt) = CONV natxt( |WBS { lv_posid }: update failed after commit - document | &&
                                |{ lv_mblnr } not posted. { lv_cmsg }| ).
    UPDATE zptp_mov_exec
       SET status = @gc_st_warn, msgty = 'W', msgid = @gc_msgid,
           msgno  = '022', msgtx = @lv_utxt
     WHERE run_id  = @gv_run_id
       AND run_seq = @gv_run_seq
       AND mblnr   = @lv_mblnr
       AND mjahr   = @lv_mjahr.
    COMMIT WORK.
    LOOP AT gt_out ASSIGNING FIELD-SYMBOL(<ls_upd>)
         WHERE mblnr = lv_mblnr AND mjahr = lv_mjahr.
      <ls_upd>-status  = gc_st_warn.
      <ls_upd>-msgty   = 'W'.
      <ls_upd>-msgid   = gc_msgid.
      <ls_upd>-msgno   = '022'.
      <ls_upd>-message = lv_utxt.
    ENDLOOP.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_PRJ_SKIP                                        [v1.9]
*&      Transfer mode 4: a line that cannot be transferred is logged with
*&      status W (message type W), one row per storage location of its
*&      project stock, and skipped. CS_OUT-MESSAGE is set by the caller.
*&---------------------------------------------------------------------*
FORM f_prj_skip USING    iv_id    TYPE symsgid
                         iv_no    TYPE symsgno
                         it_alloc TYPE gtt_alloc
                CHANGING cs_out   TYPE gty_out.
  PERFORM f_prj_skip_ty USING iv_id iv_no 'W' it_alloc CHANGING cs_out.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_PRJ_SKIP_TY                                     [v1.38]
*&      F_PRJ_SKIP with the message type: W -> status W, E -> status E
*&      (no single ZPTP_301_VALTYPE entry, 058 / 064).
*&---------------------------------------------------------------------*
FORM f_prj_skip_ty USING    iv_id    TYPE symsgid
                            iv_no    TYPE symsgno
                            iv_ty    TYPE symsgty
                            it_alloc TYPE gtt_alloc
                   CHANGING cs_out   TYPE gty_out.
  DATA ls_alloc TYPE gty_alloc.

  cs_out-status = COND #( WHEN iv_ty = 'E' THEN gc_st_err ELSE gc_st_warn ).
  CLEAR: cs_out-mblnr, cs_out-mjahr.
  IF it_alloc IS INITIAL.
    PERFORM f_add_log USING iv_id iv_no iv_ty CHANGING cs_out.
    RETURN.
  ENDIF.
  LOOP AT it_alloc INTO ls_alloc.
    cs_out-lgort_src  = ls_alloc-lgort.
    cs_out-lgort_dst  = ls_alloc-lgort_dst.
    cs_out-menge_post = ls_alloc-menge.
    PERFORM f_add_log USING iv_id iv_no iv_ty CHANGING cs_out.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_PRJ_VALTYPE                              [v1.9, v1.38]
*&      Transfer mode 4: valuation type of a batch in the target plant.
*&        batch with a valuation type      -> that one, CV_ACT blank;
*&        material not split-valuated in the target plant (v1.38): no
*&        valuation type; no batch -> CV_ACT N, else CV_ACT blank;
*&        split-valuated, batch without valuation type -> F_DETERMINE_
*&        VALTYPE, CV_ACT C; no batch -> F_DETERMINE_VALTYPE, CV_ACT N.
*&      A valuation type must exist for the material in the target plant
*&      (MBEW), as in ZPTP_SPLIT_VAL_BATCH_COPY.
*&---------------------------------------------------------------------*
FORM f_prj_valtype USING    iv_matnr TYPE matnr
                            iv_charg TYPE charg_d
                            iv_mtart TYPE mtart
                   CHANGING cv_bwtar TYPE bwtar_d
                            cv_act   TYPE c
                            cv_ok    TYPE abap_bool
                            cv_id    TYPE symsgid
                            cv_no    TYPE symsgno
                            cv_msg   TYPE bapi_msg
                            cv_info  TYPE bapi_msg.
  DATA: lv_exist TYPE abap_bool,
        lv_ok    TYPE abap_bool,
        lv_info  TYPE bapi_msg.

  CLEAR: cv_bwtar, cv_act, cv_ok, cv_id, cv_no, cv_msg, cv_info.

  SELECT SINGLE bwtar FROM mcha INTO @DATA(lv_bwtar)
    WHERE matnr = @iv_matnr AND werks = @p_wdst AND charg = @iv_charg.
  lv_exist = xsdbool( sy-subrc = 0 ).

  IF lv_exist = abap_true AND lv_bwtar IS NOT INITIAL.
    cv_bwtar = lv_bwtar.
    cv_info  = |batch { iv_charg } of plant { p_wdst }|.

  ELSEIF lcl_help=>is_split_valuated( iv_matnr = iv_matnr iv_bwkey = p_wdst ) = abap_false.
*   rule 1: not split-valuated in the target plant, no valuation type
*                                                              [v1.38]
    cv_act  = COND #( WHEN lv_exist = abap_true THEN space ELSE 'N' ).
    cv_info = |no valuation type, material not split-valuated in plant { p_wdst }| &&
              |{ COND string( WHEN lv_exist = abap_false THEN `, batch created` ) }|.
    cv_ok   = abap_true.
    RETURN.

  ELSE.
*   rule 2: ZPTP_301_VALTYPE, first movement / posting date fiscal year
*                                                              [v1.38]
    cv_act = COND #( WHEN lv_exist = abap_true THEN 'C' ELSE 'N' ).
    PERFORM f_determine_valtype USING iv_matnr iv_charg iv_mtart
                                CHANGING cv_bwtar lv_ok cv_no cv_msg lv_info.
    IF lv_ok = abap_false.
      cv_id = gc_msgid.                " 058 none, 064 several entries
      RETURN.
    ENDIF.
    cv_info = |{ lv_info }, batch { COND string( WHEN cv_act = 'C' THEN `valuation type set`
                                                                   ELSE `created` ) }|.
  ENDIF.

  IF lcl_help=>is_segment_created( iv_matnr = iv_matnr
                                   iv_bwkey = p_wdst
                                   iv_bwtar = cv_bwtar ) = abap_false.
    cv_id  = gc_msgid. cv_no = '003'.
    cv_msg = |valuation type { cv_bwtar } ({ cv_info }) not created for material { iv_matnr } | &&
             |in target plant { p_wdst }|.
    RETURN.
  ENDIF.

  cv_ok = abap_true.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_SET_BATCH_VALTYPE                               [v1.9]
*&      Transfer mode 4: valuation type set on a batch of the target plant
*&      that has none (BAPI_BATCH_CHANGE + COMMIT). Simulation: nothing is
*&      changed.
*&---------------------------------------------------------------------*
FORM f_set_batch_valtype USING    iv_matnr TYPE matnr
                                  iv_charg TYPE charg_d
                                  iv_bwtar TYPE bwtar_d
                         CHANGING cv_ok  TYPE abap_bool
                                  cv_msg TYPE bapi_msg
                                  cv_id  TYPE symsgid
                                  cv_no  TYPE symsgno
                                  cv_ty  TYPE symsgty.
  DATA: ls_att  TYPE bapibatchatt,
        ls_attx TYPE bapibatchattx,
        lt_ret  TYPE STANDARD TABLE OF bapiret2,
        ls_ret  TYPE bapiret2,
        lv_bmat TYPE bapibatchkey-material,
        lv_noid TYPE symsgid,
        lv_nono TYPE symsgno.

  CLEAR: cv_ok, cv_msg, cv_id, cv_no, cv_ty.
  lv_bmat = iv_matnr.

  IF p_test = abap_true.
    cv_ok  = abap_true.
    cv_msg = |Simulation: valuation type { iv_bwtar } would be set on batch { iv_charg } | &&
             |in plant { p_wdst }|.
    PERFORM f_add_ext_log USING iv_matnr iv_charg gc_st_test abap_true
                                space lv_noid lv_nono cv_msg.
    RETURN.
  ENDIF.

  ls_att-val_type  = iv_bwtar.
  ls_attx-val_type = abap_true.
  CALL FUNCTION 'BAPI_BATCH_CHANGE'
    EXPORTING material         = lv_bmat
              batch            = iv_charg
              plant            = p_wdst
              batchattributes  = ls_att
              batchattributesx = ls_attx
    TABLES    return           = lt_ret.

  LOOP AT lt_ret INTO ls_ret WHERE type CA 'EA'.
    EXIT.
  ENDLOOP.
  IF sy-subrc = 0.
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
    cv_ok = abap_false.
    cv_id = ls_ret-id. cv_no = ls_ret-number. cv_ty = ls_ret-type.
    cv_msg = |Valuation type { iv_bwtar } cannot be set on batch { iv_charg } in plant | &&
             |{ p_wdst }: { ls_ret-message }|.
    PERFORM f_add_ext_log USING iv_matnr iv_charg gc_st_err abap_true
                                ls_ret-type ls_ret-id ls_ret-number cv_msg.
  ELSE.
    CALL FUNCTION 'BAPI_TRANSACTION_COMMIT' EXPORTING wait = abap_true.
    cv_ok  = abap_true.
    cv_msg = |Valuation type { iv_bwtar } set on batch { iv_charg } in plant { p_wdst }|.
    PERFORM f_add_ext_log USING iv_matnr iv_charg gc_st_ok abap_true
                                'S' gc_msgid '059' cv_msg.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_POST_301_PRJ                                    [v1.9]
*&      Transfer mode 4: 301 of project stock (special stock Q) to the
*&      same WBS element in the target plant. One document per material +
*&      batch + WBS element, one item per issuing storage location, the
*&      receiving one from ZPTP_SLOC_MAP. The valuation type goes on the
*&      receiving side (MOVE_VAL_TYPE), the source plant is not
*&      split-valuated. No commit here (see F_POST_301).
*&---------------------------------------------------------------------*
FORM f_post_301_prj USING is_raw   TYPE gty_input_raw
                          it_alloc TYPE gtt_alloc
                          iv_bwtar TYPE bwtar_d
                          iv_posid TYPE ps_posid
                    CHANGING cv_mblnr TYPE mblnr
                             cv_mjahr TYPE mjahr
                             cv_msg   TYPE bapi_msg
                             cv_id    TYPE symsgid
                             cv_no    TYPE symsgno
                             cv_ty    TYPE symsgty.

  DATA: ls_head  TYPE bapi2017_gm_head_01,
        ls_code  TYPE bapi2017_gm_code,
        lt_item  TYPE STANDARD TABLE OF bapi2017_gm_item_create,
        ls_item  TYPE bapi2017_gm_item_create,
        ls_alloc TYPE gty_alloc,
        lt_ret   TYPE STANDARD TABLE OF bapiret2,
        ls_ret   TYPE bapiret2,
        lv_doc   TYPE bapi2017_gm_head_ret-mat_doc,
        lv_year  TYPE bapi2017_gm_head_ret-doc_year.

  CLEAR: cv_mblnr, cv_mjahr, cv_msg, cv_id, cv_no, cv_ty.

  ls_head-pstng_date = p_budat.
  ls_head-doc_date   = sy-datum.
  ls_head-header_txt = 'HBM Split Val'.
  ls_code-gm_code    = gc_gm_code.

  LOOP AT it_alloc INTO ls_alloc.
    CLEAR ls_item.
    ls_item-material      = is_raw-matnr.
    ls_item-plant         = p_wsrc.
    ls_item-stge_loc      = ls_alloc-lgort.
    ls_item-batch         = is_raw-charg.
    ls_item-move_type     = gc_mov_type.
    ls_item-spec_stock    = gc_sobkz_prj.        " project stock
    ls_item-val_wbs_elem  = iv_posid.            " WBS element, kept on the receiving side
    ls_item-entry_qnt     = ls_alloc-menge.
    ls_item-entry_uom     = is_raw-meins.
    ls_item-move_plant    = p_wdst.
    ls_item-move_stloc    = ls_alloc-lgort_dst.
    ls_item-move_batch    = is_raw-charg.
    ls_item-move_val_type = iv_bwtar.
    APPEND ls_item TO lt_item.
  ENDLOOP.

  IF lt_item IS INITIAL.
    cv_msg = 'No project stock by storage location - nothing posted'.
    RETURN.
  ENDIF.

  CALL FUNCTION 'BAPI_GOODSMVT_CREATE'
    EXPORTING goodsmvt_header  = ls_head
              goodsmvt_code    = ls_code
              testrun          = p_test
    IMPORTING materialdocument = lv_doc
              matdocumentyear  = lv_year
    TABLES    goodsmvt_item    = lt_item
              return           = lt_ret.

  READ TABLE lt_ret INTO ls_ret WITH KEY type = 'E'.
  IF sy-subrc <> 0.
    READ TABLE lt_ret INTO ls_ret WITH KEY type = 'A'.
  ENDIF.
  IF sy-subrc = 0.
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
    cv_id = ls_ret-id. cv_no = ls_ret-number. cv_ty = ls_ret-type.
    cv_msg = ls_ret-message.
  ELSEIF p_test = abap_true.
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
    cv_mblnr = 'SIMULATED'.
    cv_mjahr = p_budat(4).
  ELSE.
    cv_mblnr = lv_doc.
    cv_mjahr = lv_year.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_ZERO_BATCH                                      [v0.8]
*&      P_ZBAT: batch of a zero-quantity line created in the target
*&      plant, no movement. Only for a batch-managed material with a
*&      batch; otherwise CV_DONE stays false and the line is handled as a
*&      normal zero line (status Z). Option 1: the valuation type must
*&      exist in the target plant (3.3), unless P_NOVT (IV_VTCHK blank,
*&      v1.40). Option 2 carries no valuation type.
*&---------------------------------------------------------------------*
FORM f_zero_batch USING is_raw   TYPE gty_input_raw
                        iv_vtchk TYPE abap_bool
                  CHANGING cs_out  TYPE gty_out
                           ct_done TYPE gtt_done
                           cv_done TYPE abap_bool.

  DATA: ls_mrc  TYPE gty_marc,
        ls_done TYPE gty_done,
        lv_vt   TYPE bwtar_d,
        lv_cerr TYPE abap_bool,
        lv_cmsg TYPE bapi_msg,
        lv_noid TYPE symsgid,          " empty message id / number for the log
        lv_nono TYPE symsgno.

  cv_done = abap_false.
  IF is_raw-charg IS INITIAL OR is_raw-nobat = abap_true.
    RETURN.
  ENDIF.
  READ TABLE gt_marc INTO ls_mrc
       WITH TABLE KEY matnr = is_raw-matnr werks = p_wsrc.
  IF sy-subrc <> 0 OR ls_mrc-batchmgd = abap_false.
    RETURN.
  ENDIF.

  cv_done = abap_true.
  cs_out-xchpf = gc_xchpf.

  IF p_split = abap_true.
    IF iv_vtchk = abap_true AND
       lcl_help=>is_segment_created( iv_matnr = is_raw-matnr
                                     iv_bwkey = p_wdst
                                     iv_bwtar = is_raw-bwtar ) = abap_false.
      cs_out-status  = gc_st_err.
      cs_out-message = |Valuation type { is_raw-bwtar } not created in target plant { p_wdst }|.
      PERFORM f_add_log USING gc_msgid '003' 'E' CHANGING cs_out.
      RETURN.
    ENDIF.
    IF lcl_help=>is_split_valuated( iv_matnr = is_raw-matnr iv_bwkey = p_wdst ) = abap_true.
      lv_vt = is_raw-bwtar.
    ENDIF.
  ENDIF.

* log rows written so far must survive the BAPI rollback
  PERFORM f_flush_logs CHANGING lv_cerr lv_cmsg.

  READ TABLE ct_done INTO ls_done
       WITH KEY matnr = is_raw-matnr charg = is_raw-charg.
  IF sy-subrc <> 0.
    CLEAR ls_done.
    ls_done-matnr = is_raw-matnr.
    ls_done-charg = is_raw-charg.
    PERFORM f_extend_batch USING is_raw-matnr is_raw-charg lv_vt
                           CHANGING ls_done-ok  ls_done-msg
                                    ls_done-id  ls_done-no ls_done-ty.
    INSERT ls_done INTO TABLE ct_done.
  ENDIF.

  IF ls_done-ok = abap_true.
    cs_out-status  = COND #( WHEN p_test = abap_true THEN gc_st_test ELSE gc_st_ok ).
    cs_out-message = |Zero stock - batch { is_raw-charg } created in plant { p_wdst }, | &&
                     |no movement. { ls_done-msg }|.
    PERFORM f_add_log USING lv_noid lv_nono 'S' CHANGING cs_out.
  ELSE.
    cs_out-status  = gc_st_err.
    cs_out-message = |Batch extension failed. { ls_done-msg }|.
    PERFORM f_add_log USING ls_done-id ls_done-no ls_done-ty CHANGING cs_out.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_EXTEND_BATCH   (3.4 BAPI_BATCH_CREATE + COMMIT)
*&      Plant-level batch existence and valuation type read from MCHA.
*&      The new batch takes the attributes of the source batch (expiry
*&      date, production date, vendor batch, ...) and the target
*&      valuation type.                                    [v0.3-16, 17]
*&      Classification is not copied here: verify in the sandbox whether
*&      it is held at batch level above plant (shared) or must be passed
*&      in the CLASS* tables of BAPI_BATCH_CREATE.
*&---------------------------------------------------------------------*
FORM f_extend_batch USING iv_matnr TYPE matnr
                          iv_charg TYPE charg_d
                          iv_bwtar TYPE bwtar_d
                    CHANGING cv_ok  TYPE abap_bool
                             cv_msg TYPE bapi_msg
                             cv_id  TYPE symsgid
                             cv_no  TYPE symsgno
                             cv_ty  TYPE symsgty.

  DATA: ls_att  TYPE bapibatchatt,
        lt_ret  TYPE STANDARD TABLE OF bapiret2,
        ls_ret  TYPE bapiret2,
        lv_newb TYPE charg_d,
*       the material parameter of the batch BAPIs is typed
*       BAPIBATCHKEY-MATERIAL, not MATNR
        lv_bmat TYPE bapibatchkey-material,
        lv_noid TYPE symsgid,          " empty message id/no for the log
        lv_nono TYPE symsgno.

  CLEAR: cv_ok, cv_msg, cv_id, cv_no, cv_ty.

* already in target plant? Its valuation type must be the one of the
* file: a batch carries a single valuation type.           [v0.3-16]
  SELECT SINGLE charg, bwtar FROM mcha INTO @DATA(ls_mcha)
    WHERE matnr = @iv_matnr AND werks = @p_wdst AND charg = @iv_charg.
  IF sy-subrc = 0.
    IF iv_bwtar IS NOT INITIAL AND ls_mcha-bwtar IS NOT INITIAL
                               AND ls_mcha-bwtar <> iv_bwtar.
      cv_ok  = abap_false.
      cv_id  = gc_msgid. cv_no = '019'. cv_ty = 'E'.
      cv_msg = |Batch { iv_charg } exists in plant { p_wdst } with valuation type | &&
               |{ ls_mcha-bwtar }, file gives { iv_bwtar }|.
      PERFORM f_add_ext_log USING iv_matnr iv_charg gc_st_err abap_true
                                  cv_ty cv_id cv_no cv_msg.
      RETURN.
    ENDIF.
    cv_ok  = abap_true.
    cv_msg = 'Batch already exists in target plant'.
    PERFORM f_add_ext_log USING iv_matnr iv_charg gc_st_ok abap_true
                                'S' lv_noid lv_nono cv_msg.
    RETURN.
  ENDIF.

  lv_bmat = iv_matnr.

* attributes of the source batch                          [v0.3-17]
  CALL FUNCTION 'BAPI_BATCH_GET_DETAIL'
    EXPORTING material        = lv_bmat
              batch           = iv_charg
              plant           = p_wsrc
    IMPORTING batchattributes = ls_att
    TABLES    return          = lt_ret.
  LOOP AT lt_ret INTO ls_ret WHERE type CA 'EA'.
    EXIT.
  ENDLOOP.
  IF sy-subrc = 0.
    cv_ok  = abap_false.
    cv_id  = gc_msgid. cv_no = '020'. cv_ty = 'E'.
    cv_msg = |Source batch { iv_charg } cannot be read in plant { p_wsrc }: { ls_ret-message }|.
    PERFORM f_add_ext_log USING iv_matnr iv_charg gc_st_err space
                                cv_ty cv_id cv_no cv_msg.
    RETURN.
  ENDIF.
  ls_att-val_type = iv_bwtar.        " target valuation type (blank if none)

  IF p_test = abap_true.
    cv_ok  = abap_true.                        " assume creatable in sim
    cv_msg = 'Simulation: batch would be extended to target plant'.
    PERFORM f_add_ext_log USING iv_matnr iv_charg gc_st_test space
                                space lv_noid lv_nono cv_msg.
    RETURN.
  ENDIF.

  CLEAR lt_ret.
  CALL FUNCTION 'BAPI_BATCH_CREATE'
    EXPORTING material        = lv_bmat
              batch           = iv_charg
              plant           = p_wdst
              batchattributes = ls_att
    IMPORTING batch           = lv_newb
    TABLES    return          = lt_ret.

  LOOP AT lt_ret INTO ls_ret WHERE type CA 'EA'.
    EXIT.
  ENDLOOP.
  IF sy-subrc = 0.
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
    cv_ok = abap_false.
    cv_id = ls_ret-id. cv_no = ls_ret-number. cv_ty = ls_ret-type.
    cv_msg = ls_ret-message.
    PERFORM f_add_ext_log USING iv_matnr iv_charg gc_st_err space
                                ls_ret-type ls_ret-id ls_ret-number cv_msg.
  ELSE.
    CALL FUNCTION 'BAPI_TRANSACTION_COMMIT' EXPORTING wait = abap_true.
    cv_ok  = abap_true.
    cv_msg = 'Batch extended to target plant (source batch attributes copied)'.
    PERFORM f_add_ext_log USING iv_matnr iv_charg gc_st_ok space
                                'S' lv_noid lv_nono cv_msg.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_POST_CHAIN                                      [v1.0]
*&      Transfer modes 2 and 3: three material documents, each committed
*&      before the next one, because each movement needs the stock left by
*&      the previous one.
*&        1  343 (blocked -> unrestricted) / 321 (QI -> unrestricted),
*&           source plant, issuing storage locations
*&        2  301 with the target valuation type (F_POST_301)
*&        3  344 (unrestricted -> blocked) / 322 (unrestricted -> QI),
*&           target plant, receiving storage locations
*&      301 failed: the first movement is reversed in the source plant
*&      (344 / 322), the line ends in error and the stock is back where it
*&      was. Movement 3 failed: CV_PART is set, the stock is unrestricted
*&      in the target plant and the message says what to post.
*&      Simulation: only movement 1 can be checked by the BAPI.
*&      CV_MBLNR returns the 301 document.
*&---------------------------------------------------------------------*
FORM f_post_chain USING is_raw   TYPE gty_input_raw
                        it_alloc TYPE gtt_alloc
                        iv_bwtar TYPE bwtar_d
                  CHANGING cv_mblnr TYPE mblnr
                           cv_mjahr TYPE mjahr
                           cv_msg   TYPE bapi_msg
                           cv_id    TYPE symsgid
                           cv_no    TYPE symsgno
                           cv_ty    TYPE symsgty
                           cv_part  TYPE abap_bool
                           ct_steps TYPE gtt_step.

  DATA: lv_out  TYPE bwart,           " movement 1 (source plant)
        lv_in   TYPE bwart,           " movement 3 (target plant), also the reversal of 1
        lv_d1   TYPE mblnr, lv_y1 TYPE mjahr,
        lv_d2   TYPE mblnr, lv_y2 TYPE mjahr,
        lv_d3   TYPE mblnr, lv_y3 TYPE mjahr,
        lv_dr   TYPE mblnr, lv_yr TYPE mjahr,
        lv_msg  TYPE bapi_msg,
        lv_id   TYPE symsgid,
        lv_no   TYPE symsgno,
        lv_ty   TYPE symsgty,
        lv_cerr TYPE abap_bool,
        lv_cmsg TYPE bapi_msg,
        lv_none TYPE bwtar_d.

  CLEAR: cv_mblnr, cv_mjahr, cv_msg, cv_id, cv_no, cv_ty, cv_part, ct_steps.
  lv_out = COND #( WHEN gv_xfer = gc_xfer_blk THEN '343' ELSE '321' ).
  lv_in  = COND #( WHEN gv_xfer = gc_xfer_blk THEN '344' ELSE '322' ).

* --- 1. source plant: to unrestricted -----------------------------------
  PERFORM f_post_stock_type USING is_raw it_alloc lv_out p_wsrc abap_false lv_none
                            CHANGING lv_d1 lv_y1 lv_msg lv_id lv_no lv_ty.
  IF lv_d1 IS INITIAL.
    cv_id = lv_id. cv_no = lv_no. cv_ty = lv_ty.
    cv_msg = |{ lv_out } in plant { p_wsrc } failed: { lv_msg }|.
    APPEND VALUE #( bwart = lv_out status = gc_st_err msgid = lv_id msgno = lv_no
                    msgty = lv_ty message = cv_msg ) TO ct_steps.
    RETURN.
  ENDIF.

  IF p_test = abap_true.
    cv_mblnr = 'SIMULATED'.
    cv_mjahr = p_budat(4).
    cv_msg   = |Simulation OK - { lv_out } checked in plant { p_wsrc }; 301 and { lv_in } | &&
               |are checked at posting only (they need the stock moved by the { lv_out })|.
    APPEND VALUE #( bwart = lv_out status = gc_st_test mblnr = cv_mblnr mjahr = cv_mjahr
                    message = cv_msg ) TO ct_steps.
    RETURN.
  ENDIF.

  PERFORM f_commit CHANGING lv_cerr lv_cmsg.
  IF lv_cerr = abap_true.
    cv_id = gc_msgid. cv_no = '022'. cv_ty = 'E'.
    cv_msg = |{ lv_out } document { lv_d1 } not posted (update failed): { lv_cmsg }|.
    APPEND VALUE #( bwart = lv_out status = gc_st_err msgid = cv_id msgno = cv_no
                    msgty = cv_ty message = cv_msg ) TO ct_steps.
    RETURN.
  ENDIF.
  APPEND VALUE #( bwart = lv_out status = gc_st_ok mblnr = lv_d1 mjahr = lv_y1
                  message = |{ lv_out } document { lv_d1 }/{ lv_y1 }: { gv_move_txt } to | &&
                            |unrestricted in plant { p_wsrc }| ) TO ct_steps.

* --- 2. 301 to the target plant -------------------------------------------
  PERFORM f_post_301 USING is_raw it_alloc iv_bwtar
                     CHANGING lv_d2 lv_y2 lv_msg lv_id lv_no lv_ty.
  IF lv_d2 IS NOT INITIAL.
    PERFORM f_commit CHANGING lv_cerr lv_cmsg.
    IF lv_cerr = abap_true.
      CLEAR lv_d2.
      lv_id = gc_msgid. lv_no = '022'. lv_ty = 'E'.
      lv_msg = |update failed: { lv_cmsg }|.
    ENDIF.
  ENDIF.

  IF lv_d2 IS INITIAL.
    cv_id = lv_id. cv_no = lv_no. cv_ty = lv_ty.
    cv_msg = |301 failed: { lv_msg }|.
    APPEND VALUE #( bwart = gc_mov_type status = gc_st_err msgid = lv_id msgno = lv_no
                    msgty = lv_ty message = cv_msg ) TO ct_steps.
*   put the stock back where it was: reversal of movement 1
    PERFORM f_post_stock_type USING is_raw it_alloc lv_in p_wsrc abap_false lv_none
                              CHANGING lv_dr lv_yr lv_msg lv_id lv_no lv_ty.
    IF lv_dr IS NOT INITIAL.
      PERFORM f_commit CHANGING lv_cerr lv_cmsg.
      IF lv_cerr = abap_true.
        CLEAR lv_dr.
        lv_id = gc_msgid. lv_no = '022'. lv_ty = 'E'.
        lv_msg = |update failed: { lv_cmsg }|.
      ENDIF.
    ENDIF.
    IF lv_dr IS NOT INITIAL.
      cv_msg = |{ cv_msg } - { lv_out } { lv_d1 } reversed by { lv_in } { lv_dr }|.
      APPEND VALUE #( bwart = lv_in status = gc_st_ok mblnr = lv_dr mjahr = lv_yr
                      message = |{ lv_in } document { lv_dr }/{ lv_yr }: reversal of | &&
                                |{ lv_out } { lv_d1 } in plant { p_wsrc } (301 failed)| ) TO ct_steps.
    ELSE.
      cv_msg = |{ cv_msg } - REVERSAL FAILED ({ lv_msg }): { lv_out } { lv_d1 } posted, | &&
               |stock unrestricted in plant { p_wsrc } - post { lv_in } manually|.
      APPEND VALUE #( bwart = lv_in status = gc_st_err msgid = lv_id msgno = lv_no
                      msgty = lv_ty
                      message = |REVERSAL FAILED: { lv_msg } - { lv_out } { lv_d1 } posted, | &&
                                |stock unrestricted in plant { p_wsrc }, post { lv_in } manually| )
             TO ct_steps.
    ENDIF.
    RETURN.
  ENDIF.

  cv_mblnr = lv_d2.
  cv_mjahr = lv_y2.
  APPEND VALUE #( bwart = gc_mov_type status = gc_st_ok mblnr = lv_d2 mjahr = lv_y2
                  message = |301 document { lv_d2 }/{ lv_y2 }: plant { p_wsrc } to plant { p_wdst }| )
         TO ct_steps.

* --- 3. target plant: back to blocked / QI --------------------------------
  PERFORM f_post_stock_type USING is_raw it_alloc lv_in p_wdst abap_true iv_bwtar
                            CHANGING lv_d3 lv_y3 lv_msg lv_id lv_no lv_ty.
  IF lv_d3 IS NOT INITIAL.
    PERFORM f_commit CHANGING lv_cerr lv_cmsg.
    IF lv_cerr = abap_true.
      CLEAR lv_d3.
      lv_id = gc_msgid. lv_no = '022'. lv_ty = 'E'.
      lv_msg = |update failed: { lv_cmsg }|.
    ENDIF.
  ENDIF.

  IF lv_d3 IS INITIAL.
    cv_part = abap_true.
    cv_id = lv_id. cv_no = lv_no. cv_ty = 'W'.
    cv_msg = |{ lv_out } { lv_d1 } and 301 { lv_d2 } posted; { lv_in } in plant { p_wdst } | &&
             |failed: { lv_msg } - stock is unrestricted in plant { p_wdst }, post { lv_in } manually|.
    APPEND VALUE #( bwart = lv_in status = gc_st_warn msgid = lv_id msgno = lv_no msgty = 'W'
                    message = |{ lv_in } in plant { p_wdst } failed: { lv_msg } - stock is | &&
                              |unrestricted in plant { p_wdst }, post { lv_in } manually| ) TO ct_steps.
  ELSE.
    cv_msg = |{ lv_out } { lv_d1 } / 301 { lv_d2 } / { lv_in } { lv_d3 } ({ lv_y2 })|.
    APPEND VALUE #( bwart = lv_in status = gc_st_ok mblnr = lv_d3 mjahr = lv_y3
                    message = |{ lv_in } document { lv_d3 }/{ lv_y3 }: unrestricted to | &&
                              |{ gv_move_txt } in plant { p_wdst }| ) TO ct_steps.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_POST_STOCK_TYPE                                 [v1.0]
*&      Stock-type change inside one plant (343 / 344 / 321 / 322), one
*&      item per storage location of the allocation: the issuing storage
*&      location in the source plant, the receiving one (ZPTP_SLOC_MAP) in
*&      the target plant. In the target plant the item carries the target
*&      valuation type. No commit here; simulation runs with TESTRUN.
*&---------------------------------------------------------------------*
FORM f_post_stock_type USING is_raw    TYPE gty_input_raw
                             it_alloc  TYPE gtt_alloc
                             iv_bwart  TYPE bwart
                             iv_werks  TYPE werks_d
                             iv_target TYPE abap_bool
                             iv_bwtar  TYPE bwtar_d
                       CHANGING cv_mblnr TYPE mblnr
                                cv_mjahr TYPE mjahr
                                cv_msg   TYPE bapi_msg
                                cv_id    TYPE symsgid
                                cv_no    TYPE symsgno
                                cv_ty    TYPE symsgty.

  DATA: ls_head  TYPE bapi2017_gm_head_01,
        ls_code  TYPE bapi2017_gm_code,
        lt_item  TYPE STANDARD TABLE OF bapi2017_gm_item_create,
        ls_item  TYPE bapi2017_gm_item_create,
        ls_alloc TYPE gty_alloc,
        lt_ret   TYPE STANDARD TABLE OF bapiret2,
        ls_ret   TYPE bapiret2,
        lv_doc   TYPE bapi2017_gm_head_ret-mat_doc,
        lv_year  TYPE bapi2017_gm_head_ret-doc_year.

  CLEAR: cv_mblnr, cv_mjahr, cv_msg, cv_id, cv_no, cv_ty.

  ls_head-pstng_date = p_budat.
  ls_head-doc_date   = sy-datum.
  ls_head-header_txt = 'HBM Split Val'.
  ls_code-gm_code    = gc_gm_code.

  LOOP AT it_alloc INTO ls_alloc.
    CLEAR ls_item.
    ls_item-material  = is_raw-matnr.
    ls_item-plant     = iv_werks.
    ls_item-stge_loc  = COND #( WHEN iv_target = abap_true THEN ls_alloc-lgort_dst
                                                            ELSE ls_alloc-lgort ).
    ls_item-move_type = iv_bwart.
    ls_item-entry_qnt = ls_alloc-menge.
    ls_item-entry_uom = is_raw-meins.
    ls_item-val_type  = iv_bwtar.            " target plant only, blank otherwise
    IF is_raw-charg IS NOT INITIAL AND is_raw-nobat = abap_false.
      ls_item-batch = is_raw-charg.
    ENDIF.
    APPEND ls_item TO lt_item.
  ENDLOOP.

  IF lt_item IS INITIAL.
    cv_msg = 'No storage location allocated - nothing posted'.
    RETURN.
  ENDIF.

  CALL FUNCTION 'BAPI_GOODSMVT_CREATE'
    EXPORTING goodsmvt_header  = ls_head
              goodsmvt_code    = ls_code
              testrun          = p_test
    IMPORTING materialdocument = lv_doc
              matdocumentyear  = lv_year
    TABLES    goodsmvt_item    = lt_item
              return           = lt_ret.

  READ TABLE lt_ret INTO ls_ret WITH KEY type = 'E'.
  IF sy-subrc <> 0.
    READ TABLE lt_ret INTO ls_ret WITH KEY type = 'A'.
  ENDIF.
  IF sy-subrc = 0.
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
    cv_id = ls_ret-id. cv_no = ls_ret-number. cv_ty = ls_ret-type.
    cv_msg = ls_ret-message.
  ELSEIF p_test = abap_true.
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
    cv_mblnr = 'SIMULATED'.
    cv_mjahr = p_budat(4).
  ELSE.
    cv_mblnr = lv_doc.
    cv_mjahr = lv_year.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_COMMIT                                          [v1.0]
*&      Synchronous commit of one posting (transfer modes 2 / 3), so that
*&      the next movement finds the stock. Reports an update failure.
*&---------------------------------------------------------------------*
FORM f_commit CHANGING cv_err TYPE abap_bool
                       cv_msg TYPE bapi_msg.
  DATA ls_ret TYPE bapiret2.
  CLEAR: cv_err, cv_msg.
  CALL FUNCTION 'BAPI_TRANSACTION_COMMIT'
    EXPORTING wait   = abap_true
    IMPORTING return = ls_ret.
  IF ls_ret-type CA 'EA'.
    cv_err = abap_true.
    cv_msg = ls_ret-message.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_POST_301   (3.6 BAPI_GOODSMVT_CREATE)
*&      One material document per input line, one ITEM per issuing
*&      storage location. STGE_LOC = issuing location from the
*&      allocation.                                          [v0.2 - 1]
*&      MOVE_STLOC = the receiving storage location mapped in
*&      ZPTP_SLOC_MAP (same code up to v0.5).
*&                                                           [v0.6-41]
*&      The target valuation type goes in MOVE_VAL_TYPE (receiving
*&      side); VAL_TYPE (issuing side) stays blank.          [v0.3-15]
*&      No COMMIT here: the caller writes the log rows and commits them
*&      with the document (F_FLUSH_LOGS).                    [v0.3-20]
*&      Simulation: the BAPI runs with TESTRUN = 'X', then rollback.
*&                                                           [v0.3-21]
*&---------------------------------------------------------------------*
FORM f_post_301 USING is_raw   TYPE gty_input_raw
                      it_alloc TYPE gtt_alloc
                      iv_bwtar TYPE bwtar_d
                CHANGING cv_mblnr TYPE mblnr
                         cv_mjahr TYPE mjahr
                         cv_msg   TYPE bapi_msg
                         cv_id    TYPE symsgid
                         cv_no    TYPE symsgno
                         cv_ty    TYPE symsgty.

  DATA: ls_head  TYPE bapi2017_gm_head_01,
        ls_code  TYPE bapi2017_gm_code,
        lt_item  TYPE STANDARD TABLE OF bapi2017_gm_item_create,
        ls_item  TYPE bapi2017_gm_item_create,
        ls_alloc TYPE gty_alloc,
        lt_ret   TYPE STANDARD TABLE OF bapiret2,
        ls_ret   TYPE bapiret2,
        lv_doc   TYPE bapi2017_gm_head_ret-mat_doc,
        lv_year  TYPE bapi2017_gm_head_ret-doc_year.

  CLEAR: cv_mblnr, cv_mjahr, cv_msg, cv_id, cv_no, cv_ty.

  ls_head-pstng_date = p_budat.
  ls_head-doc_date   = sy-datum.
  ls_head-header_txt = 'HBM Split Val'.
  ls_code-gm_code    = gc_gm_code.

  LOOP AT it_alloc INTO ls_alloc.
    CLEAR ls_item.
    ls_item-material   = is_raw-matnr.
    ls_item-plant      = p_wsrc.
    ls_item-stge_loc   = ls_alloc-lgort.      " issuing storage location
    ls_item-move_type  = gc_mov_type.
    ls_item-entry_qnt  = ls_alloc-menge.
    ls_item-entry_uom  = is_raw-meins.
    ls_item-move_plant = p_wdst.
    ls_item-move_stloc = ls_alloc-lgort_dst.  " from ZPTP_SLOC_MAP      [v0.6-41]
*   receiving valuation type; the issuing side (VAL_TYPE) stays blank,
*   the source plant is not split-valuated              [v0.3-15, 18]
    ls_item-move_val_type = iv_bwtar.
*   The batch is passed only when the material is batch-managed. For a
*   line declaring NO_BATCH the receiving side carries the valuation
*   type alone, with no batch on either side.              [v0.2 - 11]
    IF is_raw-charg IS NOT INITIAL AND is_raw-nobat = abap_false.
      ls_item-batch      = is_raw-charg.
      ls_item-move_batch = is_raw-charg.
    ENDIF.
    APPEND ls_item TO lt_item.
  ENDLOOP.

  IF lt_item IS INITIAL.
    cv_msg = 'No storage location allocated - nothing posted'.
    RETURN.
  ENDIF.

  CALL FUNCTION 'BAPI_GOODSMVT_CREATE'
    EXPORTING goodsmvt_header = ls_head
              goodsmvt_code   = ls_code
              testrun         = p_test               " [v0.3-21]
    IMPORTING materialdocument = lv_doc
              matdocumentyear  = lv_year
    TABLES    goodsmvt_item    = lt_item
              return           = lt_ret.

  READ TABLE lt_ret INTO ls_ret WITH KEY type = 'E'.
  IF sy-subrc <> 0.
    READ TABLE lt_ret INTO ls_ret WITH KEY type = 'A'.
  ENDIF.
  IF sy-subrc = 0.
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
    cv_id = ls_ret-id. cv_no = ls_ret-number. cv_ty = ls_ret-type.
    cv_msg = ls_ret-message.
  ELSEIF p_test = abap_true.
*   the check passed; nothing may remain of the test run
    CALL FUNCTION 'BAPI_TRANSACTION_ROLLBACK'.
    cv_mblnr = 'SIMULATED'.
    cv_mjahr = p_budat(4).
  ELSE.
*   posted in the update task at the caller's commit      [v0.3-20]
    cv_mblnr = lv_doc.
    cv_mjahr = lv_year.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_ADD_LOG_LOC
*&      Log of a line rejected before the allocation: one row per
*&      storage location currently holding unrestricted stock of the
*&      material / batch, with the receiving location read from
*&      ZPTP_SLOC_MAP (blank when the location is not mapped). A single
*&      row without locations when the material / batch has no stock.
*&---------------------------------------------------------------------*
FORM f_add_log_loc USING iv_id    TYPE symsgid
                         iv_no    TYPE symsgno
                         iv_ty    TYPE symsgty
                         iv_matnr TYPE matnr
                         iv_charg TYPE charg_d
                   CHANGING cs_out TYPE gty_out.

  DATA lv_any TYPE abap_bool.

  LOOP AT gt_stock_loc INTO DATA(ls_loc)
       WHERE matnr = iv_matnr AND charg = iv_charg AND menge > 0.
    lv_any = abap_true.
    cs_out-lgort_src = ls_loc-lgort.
    CLEAR cs_out-lgort_dst.
    READ TABLE gt_sloc_map INTO DATA(ls_map)
         WITH TABLE KEY lgort_src = ls_loc-lgort.
    IF sy-subrc = 0.
      cs_out-lgort_dst = ls_map-lgort_dst.
    ENDIF.
    PERFORM f_add_log USING iv_id iv_no iv_ty CHANGING cs_out.
  ENDLOOP.

  IF lv_any = abap_false.
    PERFORM f_add_log USING iv_id iv_no iv_ty CHANGING cs_out.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_ADD_LOG   (buffer one ZPTP_MOV_EXEC row + ALV row)
*&      Stamps the run context on the output row, so the ALV mirrors
*&      ZPTP_MOV_EXEC.                                        [v0.2 - 9]
*&---------------------------------------------------------------------*
FORM f_add_log USING iv_id  TYPE symsgid
                     iv_no  TYPE symsgno
                     iv_ty  TYPE symsgty
               CHANGING cs_out TYPE gty_out.

  DATA ls_log TYPE zptp_mov_exec.
  DATA(lv_id) = iv_id.
  DATA(lv_no) = iv_no.
  DATA(lv_ty) = iv_ty.

  ADD 1 TO gv_posnr.

* warning of the line (added from SAP stock, already transferred):
* shown on every row, message type W when the row carries no error of
* its own                                               [v1.6, v1.8]
* A row posted or simulated (S / T) keeps its success message and
* type: the posting replaces the warning                     [v1.28]
  IF cs_out-autowarn IS NOT INITIAL AND cs_out-status NA 'ST'.
    IF cs_out-message NS 'WARNING:'.
      cs_out-message = |WARNING: { cs_out-autowarn } - { cs_out-message }|.
    ENDIF.
    IF lv_ty IS INITIAL OR lv_ty = 'S'.
      lv_id = gc_msgid.
      lv_no = COND #( WHEN cs_out-autono IS NOT INITIAL THEN cs_out-autono ELSE '010' ).
      lv_ty = 'W'.
    ENDIF.
  ENDIF.

* make the normalisation visible on the record itself, once
  IF cs_out-normbat = abap_true AND cs_out-message NS 'normalised'.
    cs_out-message = |{ cs_out-message } (batch value normalised to blank)|.
  ENDIF.

* batch management from the material master, on every row  [v1.21]
  PERFORM f_fill_xchpf CHANGING cs_out.

* run context on the output row
  cs_out-line_id   = gv_cur_line.                               " [v1.13]
  cs_out-run_id    = gv_run_id.
  cs_out-run_seq   = gv_run_seq.
  cs_out-run_mode  = gv_run_mode.
  cs_out-testrun   = p_test.
  cs_out-werks_src = p_wsrc.
  cs_out-werks_dst = p_wdst.
* LGORT_DST = actual receiving location, blank when nothing was
* allocated
  cs_out-msgty     = lv_ty.
  cs_out-msgid     = lv_id.
  cs_out-msgno     = lv_no.

  ls_log-run_id    = gv_run_id.
  ls_log-run_seq   = gv_run_seq.
  ls_log-posnr     = gv_posnr.
  ls_log-run_mode  = gv_run_mode.
  ls_log-testrun   = p_test.
  ls_log-matnr     = cs_out-matnr.
  ls_log-charg     = cs_out-charg.
  ls_log-charg_file = cs_out-charg_file.                        " [v1.35]
  ls_log-punct_sub = cs_out-punct_sub.                          " [v1.35]
  ls_log-xchpf     = cs_out-xchpf.
  ls_log-bwtar     = cs_out-bwtar.
  ls_log-werks_src = p_wsrc.
  ls_log-werks_dst = p_wdst.
  ls_log-lgort_src = cs_out-lgort_src.
  ls_log-lgort_dst = cs_out-lgort_dst.
  IF cs_out-bwart IS INITIAL.                                 " [v1.1]
    cs_out-bwart = gc_mov_type.
  ENDIF.
  ls_log-bwart     = cs_out-bwart.
  ls_log-budat     = p_budat.
  ls_log-menge     = COND #( WHEN cs_out-menge_post IS NOT INITIAL
                             THEN cs_out-menge_post ELSE cs_out-qty_input ).
  ls_log-meins     = cs_out-meins.
  ls_log-stock_sap = cs_out-qty_sap.
  ls_log-qty_input = cs_out-qty_input.
  ls_log-variance  = cs_out-variance.
  ls_log-status    = cs_out-status.
  ls_log-mblnr     = cs_out-mblnr.
  ls_log-mjahr     = cs_out-mjahr.
  ls_log-msgty     = lv_ty.
  ls_log-msgid     = lv_id.
  ls_log-msgno     = lv_no.
  ls_log-msgtx     = cs_out-message.
  ls_log-ernam     = sy-uname.
  ls_log-erdat     = sy-datum.
  ls_log-erzet     = sy-uzeit.
  APPEND ls_log TO gt_mov_log.

  APPEND cs_out TO gt_out.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_ADD_EXT_LOG   (buffer one ZPTP_BATCH_EXT row)
*&---------------------------------------------------------------------*
FORM f_add_ext_log USING iv_matnr TYPE matnr
                         iv_charg TYPE charg_d
                         iv_stat  TYPE c
                         iv_exist TYPE abap_bool
                         iv_ty    TYPE symsgty
                         iv_id    TYPE symsgid
                         iv_no    TYPE symsgno
                         iv_txt   TYPE bapi_msg.
  DATA ls_log TYPE zptp_batch_ext.
  ls_log-run_id        = gv_run_id.
  ls_log-run_seq       = gv_run_seq.
  ls_log-matnr         = iv_matnr.
  ls_log-charg         = iv_charg.
  ls_log-werks_dst     = p_wdst.
  ls_log-status        = iv_stat.
  ls_log-already_exist = iv_exist.
  ls_log-msgty         = iv_ty.
  ls_log-msgid         = iv_id.
  ls_log-msgno         = iv_no.
  ls_log-msgtx         = iv_txt.
  ls_log-ernam         = sy-uname.
  ls_log-erdat         = sy-datum.
  ls_log-erzet         = sy-uzeit.
  APPEND ls_log TO gt_ext_log.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_SAVE_LOGS
*&---------------------------------------------------------------------*
FORM f_save_logs.
  DATA: lv_err TYPE abap_bool,
        lv_msg TYPE bapi_msg.
  PERFORM f_flush_logs CHANGING lv_err lv_msg.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_FLUSH_LOGS                                    [v0.3-20]
*&      Writes the buffered log rows and commits. Called before every
*&      BAPI call (so that a rollback cannot discard them) and right
*&      after a posting (so that the document and its log rows share one
*&      LUW). CV_ERR reports an update-task failure returned by the
*&      commit.
*&---------------------------------------------------------------------*
FORM f_flush_logs CHANGING cv_err TYPE abap_bool
                           cv_msg TYPE bapi_msg.

  DATA: ls_ret TYPE bapiret2,
        lv_n   TYPE i,
        lv_txt TYPE string.

  CLEAR: cv_err, cv_msg.

* simulation without log: the rows stay in the ALV list (spool in a
* job) and are not written                                   [v1.34]
  IF p_test = abap_true AND p_nolog = abap_true.
    CLEAR: gt_mov_log, gt_ext_log.
    RETURN.
  ENDIF.

  IF gt_ext_log IS INITIAL AND gt_mov_log IS INITIAL.
    RETURN.
  ENDIF.

  IF gt_ext_log IS NOT INITIAL.
    lv_n = lines( gt_ext_log ).
    INSERT zptp_batch_ext FROM TABLE gt_ext_log ACCEPTING DUPLICATE KEYS.
    IF sy-dbcnt <> lv_n.
      lv_txt = |ZPTP_BATCH_EXT: { lv_n - sy-dbcnt } log row(s) not written (duplicate key)|.
      WRITE: / lv_txt COLOR COL_NEGATIVE.
    ENDIF.
    CLEAR gt_ext_log.
  ENDIF.

  IF gt_mov_log IS NOT INITIAL.
    lv_n = lines( gt_mov_log ).
    INSERT zptp_mov_exec FROM TABLE gt_mov_log ACCEPTING DUPLICATE KEYS.
    IF sy-dbcnt <> lv_n.
      lv_txt = |ZPTP_MOV_EXEC: { lv_n - sy-dbcnt } log row(s) not written (duplicate key)|.
      WRITE: / lv_txt COLOR COL_NEGATIVE.
    ENDIF.
    CLEAR gt_mov_log.
  ENDIF.

  CALL FUNCTION 'BAPI_TRANSACTION_COMMIT'
    EXPORTING wait   = abap_true
    IMPORTING return = ls_ret.
  IF ls_ret-type CA 'EA'.
    cv_err = abap_true.
    cv_msg = ls_ret-message.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_DISPLAY_ALV
*&---------------------------------------------------------------------*
FORM f_display_alv.
  DATA: lt_fcat TYPE slis_t_fieldcat_alv,
        ls_fcat TYPE slis_fieldcat_alv,
        lt_sort TYPE slis_t_sortinfo_alv,
        ls_lay  TYPE slis_layout_alv.

* status filter of the selection screen (blank = all values); it only
* concerns the display, the log has already been written
* sort key, colours and SAP variance first: the SAP variance counts
* the rows that the status filter may hide                    [v1.17]
  PERFORM f_alv_decorate.
  DELETE gt_out WHERE status NOT IN s_stat.
* only the rows whose SAP variance is 0 or more              [v1.30]
  IF p_svpos = abap_true.
    DELETE gt_out WHERE sap_var < 0.
  ENDIF.
  IF gt_out IS INITIAL.
    MESSAGE COND string( WHEN p_svpos = abap_true
                         THEN `No row matches the selected status values with a SAP variance of 0 or more`
                         ELSE `No row matches the selected status values` ) TYPE 'S'
            DISPLAY LIKE 'W'.
    RETURN.
  ENDIF.
* background: grouped by status; online: in the order of the file, so
* that a line keeps its place when it is posted              [v1.13]
  IF p_onl = abap_true.
    SORT gt_out STABLE BY line_id.
  ELSE.
    SORT gt_out STABLE BY sort_key msgid msgno matnr charg lgort_src.
  ENDIF.
  PERFORM f_alv_bands.                                          " [v1.18]

  DEFINE add_col.
    CLEAR ls_fcat.
    ls_fcat-fieldname = &1. ls_fcat-seltext_l = &2.
    ls_fcat-seltext_m = &2. ls_fcat-seltext_s = &2.
    APPEND ls_fcat TO lt_fcat.
  END-OF-DEFINITION.
  IF p_onl = abap_true.                                         " [v1.13]
    add_col 'LINE_ID'  'Line'.
  ENDIF.
  add_col 'RUN_ID'     'RUN_ID'.                              " first column [v1.6]
  add_col 'STATUS'     'Status'.
  add_col 'MATNR'      'Material'.
  add_col 'CHARG'      'Batch'.
  add_col 'CHARG_FILE' 'File batch'.                          " [v1.35]
  add_col 'PUNCT_SUB'  'Punct. swapped'.                      " [v1.35]
  add_col 'XCHPF'      'BatchMgd'.
  add_col 'BWTAR'      'Val.Type'.
  IF gv_xfer = gc_xfer_prj.                                     " [v1.9]
    add_col 'POSID'    'WBS element'.
  ENDIF.
  add_col 'WERKS_SRC'  'Src Plant'.
  add_col 'LGORT_SRC'  'Src SLoc'.
  add_col 'WERKS_DST'  'Dst Plant'.
  add_col 'LGORT_DST'  'Dst SLoc'.
  add_col 'MENGE_POST' 'Qty Posted'.
  add_col 'MEINS'      'UoM'.
  add_col 'QTY_INPUT'  'File Qty'.
  add_col 'QTY_SAP'    'SAP Stock'.
  add_col 'VARIANCE'   'File Variance'.                       " renamed [v1.17]
  add_col 'SAP_VAR'    'SAP Variance'.                        " [v1.17]
  add_col 'BWART'      'Mvt type'.
  add_col 'MBLNR'      'Mat.Doc'.
  add_col 'MJAHR'      'Year'.
  add_col 'MSGTY'      'Msg Type'.
  add_col 'MSGID'      'Msg Class'.
* hidden, can be shown again with the layout button          [v1.31]
  ls_fcat-no_out = abap_true.
  MODIFY lt_fcat FROM ls_fcat INDEX lines( lt_fcat ).
  add_col 'MSGNO'      'Msg No'.
  add_col 'MESSAGE'    'Message'.
  add_col 'RUN_SEQ'    'Seq'.
  add_col 'RUN_MODE'   'Mode'.
  add_col 'TESTRUN'    'Simulation'.
  add_col 'NORMBAT'    'Batch normalised'.
* technical sort key, not displayed
  add_col 'SORT_KEY'   'Sort'.
  ls_fcat-no_out = abap_true.
  MODIFY lt_fcat FROM ls_fcat INDEX lines( lt_fcat ).
* grouped by status (a separator line between two statuses), then by
* message (class / number), then by material and batch
  IF p_onl = abap_true.                                         " [v1.13]
    lt_sort = VALUE #( ( spos = 1 fieldname = 'LINE_ID' up = abap_true ) ).
  ELSE.
  lt_sort = VALUE #( ( spos = 1 fieldname = 'SORT_KEY' up = abap_true )
                     ( spos = 2 fieldname = 'STATUS'   up = abap_true group = 'UL' )
                     ( spos = 3 fieldname = 'MSGID'    up = abap_true )
                     ( spos = 4 fieldname = 'MSGNO'    up = abap_true )
                     ( spos = 5 fieldname = 'MATNR'    up = abap_true )
                     ( spos = 6 fieldname = 'CHARG'    up = abap_true ) ).
  ENDIF.
  ls_lay-colwidth_optimize = abap_true.
  ls_lay-info_fieldname    = 'ROWCOLOR'.
  ls_lay-coltab_fieldname  = 'CELLCOL'.                        " [v1.18]
* online: selection box, "Post" button and its handler        [v1.13]
  DATA: lv_pfst TYPE slis_formname,
        lv_ucom TYPE slis_formname.
  IF p_onl = abap_true.
    ls_lay-box_fieldname = 'SEL'.
    lv_pfst = 'F_SET_STATUS'.
    lv_ucom = 'F_USER_COMMAND'.
  ENDIF.
  CALL FUNCTION 'REUSE_ALV_GRID_DISPLAY'
    EXPORTING i_callback_program       = sy-repid
              i_callback_pf_status_set = lv_pfst
              i_callback_user_command  = lv_ucom
              is_layout   = ls_lay
              it_fieldcat = lt_fcat
              it_sort     = lt_sort
    TABLES    t_outtab    = gt_out
    EXCEPTIONS program_error = 1 OTHERS = 2.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_ALV_DECORATE                      [v1.13, v1.17, v1.22]
*&      Sort key (display order of the status), cell colours and SAP
*&      variance of every ALV row; called at display and after an online
*&      posting.
*&---------------------------------------------------------------------*
FORM f_alv_decorate.
  TYPES: BEGIN OF lty_qty,
           matnr TYPE matnr,
           charg TYPE charg_d,
           posid TYPE ps_posid,
           stock TYPE menge_d,      " SAP stock of the type moved, read at the start of the run
           plan  TYPE menge_d,      " quantity the run transfers
         END OF lty_qty.
  DATA: lt_qty   TYPE SORTED TABLE OF lty_qty WITH UNIQUE KEY matnr charg posid,
        lv_posid TYPE ps_posid.

* SAP variance per material + batch (+ WBS element in mode 4)  [v1.22]
* quantity the run transfers: the lines that can be posted, with the
* quantity of the file, forced to the source stock (P_FQTY), or the
* whole stock (option 2, mode 4); whether posted yet or not
  LOOP AT gt_input_raw INTO DATA(ls_pln) WHERE bad = abap_false.
    CLEAR lv_posid.
    IF gv_xfer = gc_xfer_prj.
      PERFORM f_posid USING ls_pln-pspnr CHANGING lv_posid.
    ENDIF.
    READ TABLE lt_qty ASSIGNING FIELD-SYMBOL(<ls_qty>)
         WITH TABLE KEY matnr = ls_pln-matnr charg = ls_pln-charg posid = lv_posid.
    IF sy-subrc <> 0.
      INSERT VALUE lty_qty( matnr = ls_pln-matnr charg = ls_pln-charg posid = lv_posid )
             INTO TABLE lt_qty ASSIGNING <ls_qty>.
    ENDIF.
    <ls_qty>-plan = <ls_qty>-plan + ls_pln-menge.
  ENDLOOP.

* SAP stock of the type moved (all storage locations)
  IF gv_xfer = gc_xfer_prj.
    LOOP AT gt_prj_loc INTO DATA(ls_ploc).
      PERFORM f_posid USING ls_ploc-pspnr CHANGING lv_posid.
      READ TABLE lt_qty ASSIGNING <ls_qty>
           WITH TABLE KEY matnr = ls_ploc-matnr charg = ls_ploc-charg posid = lv_posid.
      IF sy-subrc <> 0.
        INSERT VALUE lty_qty( matnr = ls_ploc-matnr charg = ls_ploc-charg posid = lv_posid )
               INTO TABLE lt_qty ASSIGNING <ls_qty>.
      ENDIF.
      <ls_qty>-stock = <ls_qty>-stock + ls_ploc-menge.
    ENDLOOP.
  ELSE.
    LOOP AT gt_stock INTO DATA(ls_sstk).
      READ TABLE lt_qty ASSIGNING <ls_qty>
           WITH TABLE KEY matnr = ls_sstk-matnr charg = ls_sstk-charg posid = space.
      IF sy-subrc <> 0.
        INSERT VALUE lty_qty( matnr = ls_sstk-matnr charg = ls_sstk-charg )
               INTO TABLE lt_qty ASSIGNING <ls_qty>.
      ENDIF.
      <ls_qty>-stock = <ls_qty>-stock + ls_sstk-mfree.
    ENDLOOP.
  ENDIF.

* grouped by status: simulation (T) and success (S) first, then the
* other statuses; the original order is kept inside a status
  CONSTANTS lc_order TYPE string VALUE 'TSEWZIXR'.
  CONSTANTS lc_svtag TYPE string VALUE '[WARNING: SAP variance'.   " [v1.20]
  DATA lv_col TYPE i.                                              " [v1.28]
  LOOP AT gt_out ASSIGNING FIELD-SYMBOL(<ls_out>).
    DATA(lv_pos) = find( val = lc_order sub = <ls_out>-status ).
    <ls_out>-sort_key = COND #( WHEN lv_pos >= 0 THEN lv_pos ELSE 9 ).
*   status colour (inverse = coloured background) on the cells Status,
*   Msg Type and Message: red for message type E / A / I, yellow for W,
*   green for a simulated or posted line (T, S); a line ready to post
*   (R, online) has none. The row colour shows the material  [v1.18]
    PERFORM f_status_color USING <ls_out> CHANGING lv_col.          " [v1.28]
    CLEAR <ls_out>-cellcol.
    IF lv_col > 0.
      <ls_out>-cellcol = VALUE #(
        ( fieldname = 'STATUS'  color-col = lv_col color-int = 1 color-inv = 1 )
        ( fieldname = 'MSGTY'   color-col = lv_col color-int = 1 color-inv = 1 )
        ( fieldname = 'MESSAGE' color-col = lv_col color-int = 1 color-inv = 1 ) ).
    ENDIF.
*   batch management from the material master                [v1.21]
    PERFORM f_fill_xchpf CHANGING <ls_out>.
*   SAP variance: SAP stock - quantity transferred; blank on run rows
    CLEAR <ls_out>-sap_var.
*   warning of an earlier calculation removed, set again below [v1.20]
    FIND lc_svtag IN <ls_out>-message MATCH OFFSET DATA(lv_tagoff).
    IF sy-subrc = 0 AND lv_tagoff = 0.
      CLEAR <ls_out>-message.
    ELSEIF sy-subrc = 0.
      <ls_out>-message = <ls_out>-message(lv_tagoff).
    ENDIF.
    IF <ls_out>-matnr IS NOT INITIAL.
      READ TABLE lt_qty INTO DATA(ls_sum)
           WITH TABLE KEY matnr = <ls_out>-matnr charg = <ls_out>-charg posid = <ls_out>-posid.
      IF sy-subrc = 0.
        <ls_out>-sap_var = ls_sum-stock - ls_sum-plan.
*       0 or more: the stock covers the quantity to transfer   [v1.27]
        IF <ls_out>-sap_var >= 0.
          APPEND VALUE #( fieldname = 'SAP_VAR' color-col = 5 color-int = 1 color-inv = 1 )
                 TO <ls_out>-cellcol.
        ENDIF.
      ENDIF.
*     more to transfer than the SAP stock: red cell             [v1.19]
      IF <ls_out>-sap_var < 0.
        APPEND VALUE #( fieldname = 'SAP_VAR' color-col = 6 color-int = 1 color-inv = 1 )
               TO <ls_out>-cellcol.
*       warning at the end of the message                      [v1.20]
        <ls_out>-message = |{ <ls_out>-message } { lc_svtag } { <ls_out>-sap_var } | &&
                           |{ <ls_out>-meins }: more to transfer than the SAP stock in | &&
                           |plant { p_wsrc } - check the stock (MMBE) and the file]|.
      ENDIF.
    ENDIF.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_ONLINE_LIST                                     [v1.13]
*&      Online mode: one ALV row per input line, status R (ready), with
*&      the quantity that would be posted. Nothing is posted. A line that
*&      cannot be posted (rejected by a file check, or zero quantity
*&      without P_ZBAT) is processed and logged at once, as in background
*&      mode. GT_LINE keeps the state of every line.
*&---------------------------------------------------------------------*
FORM f_online_list.
  DATA: ls_raw TYPE gty_input_raw,
        ls_out TYPE gty_out,
        ls_stk TYPE gty_stock.

  CLEAR: gt_done, gt_prj_vt, gt_line.

  LOOP AT gt_input_raw INTO ls_raw.
    gv_cur_line = sy-tabix.

*   nothing to post: logged now, exactly as in background mode
    IF gv_xfer <> gc_xfer_prj AND
       ( ls_raw-bad = abap_true OR ( ls_raw-menge = 0 AND p_zbat = abap_false ) ).
      PERFORM f_process_line USING ls_raw.
      INSERT VALUE gty_line( id = gv_cur_line state = gc_ln_none ) INTO TABLE gt_line.
      CONTINUE.
    ENDIF.

    CLEAR ls_out.
    ls_out-line_id    = gv_cur_line.
    ls_out-run_id     = gv_run_id.
    ls_out-run_seq    = gv_run_seq.
    ls_out-run_mode   = gv_run_mode.
    ls_out-testrun    = p_test.
    ls_out-matnr      = ls_raw-matnr.
    ls_out-charg      = ls_raw-charg.
    ls_out-charg_file = ls_raw-charg_file.                      " [v1.35]
    ls_out-punct_sub  = ls_raw-punct.                           " [v1.35]
    ls_out-bwtar      = ls_raw-bwtar.
    ls_out-werks_src  = p_wsrc.
    ls_out-werks_dst  = p_wdst.
    ls_out-menge_post = ls_raw-menge.
    ls_out-qty_input  = COND #( WHEN ls_raw-frc = abap_true THEN ls_raw-mfile
                                                            ELSE ls_raw-menge ).
    ls_out-meins      = ls_raw-meins.
    ls_out-normbat    = ls_raw-norm.
    IF gv_xfer = gc_xfer_prj.
      ls_out-xchpf   = gc_xchpf.
      ls_out-qty_sap = ls_raw-menge.
      READ TABLE gt_wbs INTO DATA(ls_wbs) WITH TABLE KEY pspnr = ls_raw-pspnr.
      IF sy-subrc = 0.
        ls_out-posid = ls_wbs-posid.
      ELSE.
        ls_out-posid = ls_raw-pspnr.
      ENDIF.
    ELSE.
      READ TABLE gt_stock INTO ls_stk
           WITH TABLE KEY matnr = ls_raw-matnr charg = ls_raw-charg.
      IF sy-subrc = 0.
        ls_out-xchpf   = ls_stk-xchpf.
        ls_out-qty_sap = ls_stk-menge.
      ENDIF.
    ENDIF.
    ls_out-status  = gc_st_ready.
    ls_out-message = |Ready - tick the line and press Post: { ls_raw-menge } { ls_raw-meins } | &&
                     |of { gv_move_txt }| &&
                     |{ COND string( WHEN ls_raw-menge = 0
                                     THEN ' (zero quantity: batch creation only)' ) }|.
    IF ls_raw-warn IS NOT INITIAL.
      ls_out-message = |WARNING: { ls_raw-warn } - { ls_out-message }|.
    ENDIF.
    APPEND ls_out TO gt_out.
    INSERT VALUE gty_line( id = gv_cur_line state = gc_ln_ready ) INTO TABLE gt_line.
  ENDLOOP.
  CLEAR gv_cur_line.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_SET_STATUS                                      [v1.13]
*&      ALV callback, online mode: GUI status ZMIG_ALV (SE41), i.e. the
*&      standard ALV toolbar plus the "Post" button (function POST).
*&---------------------------------------------------------------------*
FORM f_set_status USING rt_extab TYPE slis_t_extab.
  SET PF-STATUS gc_status EXCLUDING rt_extab.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_USER_COMMAND                      [v1.13, v1.14, v1.16]
*&      ALV callback, online mode. Double-click (&IC1): F_SELECT_MATERIAL.
*&      "Post" (POST): the ticked lines that are ready or failed at an
*&      earlier posting (v1.16; v1.13: one line only), after one
*&      confirmation, in file order, each by F_ONLINE_POST_LINE: checked
*&      and posted exactly as in background mode, logged in
*&      ZPTP_MOV_EXEC, its rows replaced by the result rows.
*&      Posted or simulated: state D, cannot be posted again. Failed:
*&      state F, can be posted again once the cause is fixed. 301 failed
*&      and its reversal too (modes 2 / 3): state D, the stock must be
*&      put back by hand first.
*&---------------------------------------------------------------------*
FORM f_user_command USING r_ucomm     TYPE sy-ucomm
                          rs_selfield TYPE slis_selfield.
  DATA: lt_ids    TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line,
        lt_todo   TYPE STANDARD TABLE OF i WITH DEFAULT KEY,
        lv_id     TYPE i,
        lv_skip   TYPE i,
        lv_ndone  TYPE i,
        lv_nfail  TYPE i,
        lv_nrev   TYPE i,
        lv_res    TYPE c LENGTH 1,
        lv_answer TYPE c,
        ls_raw    TYPE gty_input_raw,
        lv_verb   TYPE string,
        lv_title  TYPE string,
        lv_quest  TYPE string,
        lv_text   TYPE string.

  CHECK p_onl = abap_true.

* double-click: tick every row of the material clicked, untick the
* others                                                      [v1.14]
  IF r_ucomm = gc_dclick.
    PERFORM f_select_material USING rs_selfield.
    RETURN.
  ENDIF.

  CHECK r_ucomm = gc_post.

  lv_verb = COND #( WHEN p_test = abap_true THEN `simulated` ELSE `posted` ).

* ticked lines (a line may show several rows: they count as one)
  LOOP AT gt_out INTO DATA(ls_sel) WHERE sel = abap_true AND line_id > 0.
    INSERT ls_sel-line_id INTO TABLE lt_ids.
  ENDLOOP.
  IF lt_ids IS INITIAL.
    MESSAGE 'Tick the line(s) to post first (selection column on the left)' TYPE 'S'
            DISPLAY LIKE 'W'.
    RETURN.
  ENDIF.

* lines that can be posted: ready, or failed at an earlier posting;
* the others (posted, simulated, nothing to post) are skipped  [v1.16]
  LOOP AT lt_ids INTO lv_id.
    READ TABLE gt_line INTO DATA(ls_line) WITH TABLE KEY id = lv_id.
    IF sy-subrc = 0 AND ( ls_line-state = gc_ln_ready OR ls_line-state = gc_ln_failed ).
      APPEND lv_id TO lt_todo.
    ELSE.
      lv_skip = lv_skip + 1.
    ENDIF.
  ENDLOOP.
  IF lt_todo IS INITIAL.
    MESSAGE |None of the ticked lines can be { lv_verb } (already { lv_verb }, or nothing to | &&
            |post) - see their message| TYPE 'S' DISPLAY LIKE 'W'.
    RETURN.
  ENDIF.

* one confirmation for all the lines
  lv_title = COND #( WHEN p_test = abap_true THEN `Simulate` ELSE `Post` ).
  IF lines( lt_todo ) = 1.
    READ TABLE lt_todo INTO lv_id INDEX 1.
    READ TABLE gt_input_raw INTO ls_raw INDEX lv_id.
    lv_quest = |{ lv_title } line { lv_id }: { ls_raw-menge } { ls_raw-meins } of material | &&
               |{ ls_raw-matnr }| &&
               |{ COND string( WHEN ls_raw-charg IS NOT INITIAL
                               THEN | batch { ls_raw-charg }| ) }| &&
               | from plant { p_wsrc } to plant { p_wdst }?|.
  ELSE.
    lv_quest = |{ lv_title } { lines( lt_todo ) } lines from plant { p_wsrc } to plant | &&
               |{ p_wdst }, one after the other?|.
  ENDIF.
  IF lv_skip > 0.
    lv_quest = |{ lv_quest } ({ lv_skip } ticked line(s) skipped: already { lv_verb } | &&
               |or nothing to post)|.
  ENDIF.
  lv_title = |{ lv_title } lines|.
  CALL FUNCTION 'POPUP_TO_CONFIRM'
    EXPORTING
      titlebar       = lv_title
      text_question  = lv_quest
      text_button_1  = 'Post'
      text_button_2  = 'Cancel'
      default_button = '2'
    IMPORTING
      answer         = lv_answer.
  IF lv_answer <> '1'.
    RETURN.
  ENDIF.

* in the order of the file, as in background mode
  LOOP AT lt_todo INTO lv_id.
    PERFORM f_online_post_line USING lv_id CHANGING lv_res.
    CASE lv_res.
      WHEN gc_ln_done.   lv_ndone = lv_ndone + 1.
      WHEN 'X'.          lv_nrev  = lv_nrev + 1.
      WHEN OTHERS.       lv_nfail = lv_nfail + 1.
    ENDCASE.
  ENDLOOP.

  PERFORM f_alv_decorate.
  SORT gt_out STABLE BY line_id.
  PERFORM f_alv_bands.                                          " [v1.18]
  LOOP AT gt_out ASSIGNING FIELD-SYMBOL(<ls_out>) WHERE sel = abap_true.
    CLEAR <ls_out>-sel.
  ENDLOOP.

  lv_text = |{ lv_ndone } line(s) { lv_verb }, { lv_nfail } failed| &&
            |{ COND string( WHEN lv_nrev > 0
                            THEN |, { lv_nrev } with failed reversal (put the stock back by hand)| ) }| &&
            |{ COND string( WHEN lv_skip > 0 THEN |, { lv_skip } skipped| ) }| &&
            | - RUN_ID { gv_run_id } seq { gv_run_seq }| &&
            |{ COND string( WHEN lv_nfail > 0
                            THEN `; failed lines can be posted again once the cause is fixed` ) }|.
  IF lv_nfail > 0 OR lv_nrev > 0.
    MESSAGE lv_text TYPE 'S' DISPLAY LIKE 'E'.
  ELSE.
    MESSAGE lv_text TYPE 'S'.
  ENDIF.

  rs_selfield-refresh    = abap_true.
  rs_selfield-row_stable = abap_true.
  rs_selfield-col_stable = abap_true.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_ONLINE_POST_LINE                                [v1.16]
*&      Online mode: checks and posts one input line exactly as in
*&      background mode (F_PROCESS_LINE / F_PROCESS_PRJ_LINE), saves its
*&      log rows and replaces its ALV rows with the result rows.
*&      CV_RES: D posted / simulated, F failed (can be posted again),
*&      X 301 failed and its reversal too (closed, stock to put back by
*&      hand). GT_LINE gets the new state of the line.
*&---------------------------------------------------------------------*
FORM f_online_post_line USING    iv_id  TYPE i
                        CHANGING cv_res TYPE c.
  DATA: ls_raw   TYPE gty_input_raw,
        lv_old   TYPE i,
        lv_done  TYPE abap_bool,
        lv_rfail TYPE abap_bool.

  cv_res = gc_ln_failed.
  READ TABLE gt_line ASSIGNING FIELD-SYMBOL(<ls_line>) WITH TABLE KEY id = iv_id.
  CHECK sy-subrc = 0.
  READ TABLE gt_input_raw INTO ls_raw INDEX iv_id.
  CHECK sy-subrc = 0.

* a batch extension or valuation type that failed earlier in the
* session is tried again
  DELETE gt_done   WHERE matnr = ls_raw-matnr AND charg = ls_raw-charg AND ok = abap_false.
  DELETE gt_prj_vt WHERE matnr = ls_raw-matnr AND charg = ls_raw-charg AND ok = abap_false.

* the line goes through the checks and the posting of background mode
  lv_old = lines( gt_out ).
  gv_cur_line = iv_id.
  IF gv_xfer = gc_xfer_prj.
    PERFORM f_process_prj_line USING ls_raw.
  ELSE.
    PERFORM f_process_line USING ls_raw.
  ENDIF.
  PERFORM f_save_logs.
  CLEAR gv_cur_line.

* the rows shown so far for the line give way to the result rows
  DELETE gt_out FROM 1 TO lv_old WHERE line_id = iv_id.

* result: posted / simulated, or failed (can be posted again)
  LOOP AT gt_out INTO DATA(ls_res) WHERE line_id = iv_id.
    IF ls_res-status = gc_st_test
       OR ( ls_res-bwart = gc_mov_type AND ls_res-mblnr IS NOT INITIAL AND ls_res-msgno <> '022'
            AND ( ls_res-status = gc_st_ok OR ls_res-status = gc_st_warn ) )
       OR ( ls_res-status = gc_st_ok AND ls_res-mblnr IS INITIAL ).   " zero stock: batch created
      lv_done = abap_true.
    ENDIF.
    IF ( ls_res-bwart = '344' OR ls_res-bwart = '322' ) AND ls_res-status = gc_st_err.
      lv_rfail = abap_true.                  " reversal failed: stock left unrestricted
    ENDIF.
  ENDLOOP.

  IF lv_done = abap_true.
    cv_res = gc_ln_done.
  ELSEIF lv_rfail = abap_true.
    cv_res = 'X'.
  ENDIF.
  <ls_line>-state = COND #( WHEN lv_done = abap_true OR lv_rfail = abap_true
                            THEN gc_ln_done ELSE gc_ln_failed ).
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_SELECT_MATERIAL                                 [v1.14]
*&      Online ALV, double-click on a row: every row of the same material
*&      is ticked and the rows of the other materials are unticked. When
*&      all the rows of that material are already ticked, they are
*&      unticked (toggle).
*&---------------------------------------------------------------------*
FORM f_select_material USING rs_selfield TYPE slis_selfield.
  DATA: lv_all  TYPE abap_bool VALUE abap_true,
        lv_rows TYPE i,
        lv_nlin TYPE i,
        lt_ids  TYPE SORTED TABLE OF i WITH UNIQUE KEY table_line.

  READ TABLE gt_out INTO DATA(ls_hit) INDEX rs_selfield-tabindex.
  IF sy-subrc <> 0 OR ls_hit-matnr IS INITIAL.
    RETURN.                                  " run row without material
  ENDIF.

  LOOP AT gt_out TRANSPORTING NO FIELDS WHERE matnr = ls_hit-matnr AND sel = abap_false.
    lv_all = abap_false.
    EXIT.
  ENDLOOP.

  LOOP AT gt_out ASSIGNING FIELD-SYMBOL(<ls_out>).
    IF <ls_out>-matnr = ls_hit-matnr AND lv_all = abap_false.
      <ls_out>-sel = abap_true.
      lv_rows = lv_rows + 1.
      IF <ls_out>-line_id > 0.
        INSERT <ls_out>-line_id INTO TABLE lt_ids.
      ENDIF.
    ELSE.
      CLEAR <ls_out>-sel.
    ENDIF.
  ENDLOOP.

  lv_nlin = lines( lt_ids ).
  IF lv_all = abap_true.
    MESSAGE |Material { ls_hit-matnr }: selection removed| TYPE 'S'.
  ELSEIF lv_nlin > 1.
    MESSAGE |Material { ls_hit-matnr }: { lv_rows } row(s) of { lv_nlin } lines selected| TYPE 'S'.
  ELSE.
    MESSAGE |Material { ls_hit-matnr }: { lv_rows } row(s) selected| TYPE 'S'.
  ENDIF.

  rs_selfield-refresh    = abap_true.
  rs_selfield-row_stable = abap_true.
  rs_selfield-col_stable = abap_true.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_ALV_BANDS                                [v1.18, v1.23]
*&      Row colour: two light colours alternate at each change of
*&      material, in the order of GT_OUT (call it after sorting). Run
*&      rows without material keep the default colour. A red (E / A / I),
*&      yellow (W) or green (S / T) row is coloured whole instead
*&      (v1.23, v1.24). Sorting again in
*&      the ALV keeps the colours of the first display.
*&---------------------------------------------------------------------*
FORM f_alv_bands.
  CONSTANTS: lc_band1 TYPE c LENGTH 4 VALUE 'C200',   " light grey / white
             lc_band2 TYPE c LENGTH 4 VALUE 'C410'.   " light blue
  DATA: lv_matnr TYPE matnr,
        lv_alt   TYPE abap_bool,
        lv_col   TYPE i.

  LOOP AT gt_out ASSIGNING FIELD-SYMBOL(<ls_out>).
    CLEAR <ls_out>-rowcolor.
    IF <ls_out>-matnr IS NOT INITIAL.
      IF <ls_out>-matnr <> lv_matnr.
        IF lv_matnr IS NOT INITIAL.
          lv_alt = xsdbool( lv_alt = abap_false ).
        ENDIF.
        lv_matnr = <ls_out>-matnr.
      ENDIF.
      <ls_out>-rowcolor = COND #( WHEN lv_alt = abap_true THEN lc_band2 ELSE lc_band1 ).
    ENDIF.
*   red (E / A / I), yellow (W) and green (S / T) colour the whole
*   row, over the band                                 [v1.23, v1.24]
    PERFORM f_status_color USING <ls_out> CHANGING lv_col.
    CASE lv_col.
      WHEN 6. <ls_out>-rowcolor = 'C611'.
      WHEN 3. <ls_out>-rowcolor = 'C311'.
      WHEN 5. <ls_out>-rowcolor = 'C511'.
    ENDCASE.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_FILL_XCHPF                                      [v1.21]
*&      Batch management flag of a row from the material master buffer
*&      (GT_MARC): source plant, else target plant. Rows without material
*&      (run rows) or whose material is not in the buffer are left as
*&      they are.
*&---------------------------------------------------------------------*
FORM f_fill_xchpf CHANGING cs_out TYPE gty_out.
  CHECK cs_out-matnr IS NOT INITIAL.
  READ TABLE gt_marc INTO DATA(ls_mrc)
       WITH TABLE KEY matnr = cs_out-matnr werks = p_wsrc.
  IF sy-subrc <> 0.
    READ TABLE gt_marc INTO ls_mrc
         WITH TABLE KEY matnr = cs_out-matnr werks = p_wdst.
  ENDIF.
  CHECK sy-subrc = 0.
  cs_out-xchpf = COND #( WHEN ls_mrc-batchmgd = abap_true THEN gc_xchpf ELSE space ).
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_POSID                                           [v1.22]
*&      WBS element: internal number -> external key (as in the ALV).
*&---------------------------------------------------------------------*
FORM f_posid USING    iv_pspnr TYPE ps_psp_pnr
             CHANGING cv_posid TYPE ps_posid.
  READ TABLE gt_wbs INTO DATA(ls_wbs) WITH TABLE KEY pspnr = iv_pspnr.
  IF sy-subrc = 0.
    cv_posid = ls_wbs-posid.
  ELSE.
    cv_posid = iv_pspnr.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_STATUS_COLOR                                    [v1.28]
*&      Status colour of a row: 6 red (status E, message type E / A / I),
*&      5 green (posted or simulated, status S / T, whatever the message
*&      type), 3 yellow (status W or message type W), 0 none.
*&---------------------------------------------------------------------*
FORM f_status_color USING    is_out TYPE gty_out
                    CHANGING cv_col TYPE i.
  cv_col = COND #(
    WHEN is_out-status = gc_st_err OR is_out-msgty CA 'EAI'    THEN 6
    WHEN is_out-status CA 'TS'                                  THEN 5
    WHEN is_out-status = gc_st_warn OR is_out-msgty = 'W'      THEN 3
    WHEN is_out-msgty = 'S'                                     THEN 5
    ELSE 0 ).
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_KEEP_FILE_ITEMS                                 [v1.33]
*&      P_FONLY, option 1: a usable file line is treated only when its
*&      material is extended to the source plant (MARC) and, for a line
*&      with a batch, the batch exists in the source plant (MCHA). Other
*&      lines are removed from GT_INPUT_RAW and logged with status X
*&      (ZPTP_SPLIT_VAL 061). Lines already rejected by a file check stay
*&      and are reported as errors, as before.
*&---------------------------------------------------------------------*
FORM f_keep_file_items.
  TYPES: BEGIN OF lty_bat,
           matnr TYPE matnr,
           charg TYPE charg_d,
         END OF lty_bat.
  DATA: lt_key  TYPE STANDARD TABLE OF lty_bat WITH DEFAULT KEY,
        lt_bat  TYPE SORTED TABLE OF lty_bat WITH UNIQUE KEY matnr charg,
        lt_keep TYPE gtt_input_raw,
        ls_out  TYPE gty_out,
        lv_why  TYPE string.

  CHECK p_fonly = abap_true AND p_split = abap_true.

* batches of the file that exist in the source plant
  LOOP AT gt_input_raw INTO DATA(ls_raw)
       WHERE bad = abap_false AND charg IS NOT INITIAL AND nobat = abap_false.
    APPEND VALUE #( matnr = ls_raw-matnr charg = ls_raw-charg ) TO lt_key.
  ENDLOOP.
  IF lt_key IS NOT INITIAL.
    SELECT matnr, charg FROM mcha
      FOR ALL ENTRIES IN @lt_key
      WHERE matnr = @lt_key-matnr
        AND werks = @p_wsrc
        AND charg = @lt_key-charg
      INTO CORRESPONDING FIELDS OF TABLE @lt_bat.
  ENDIF.

  LOOP AT gt_input_raw INTO ls_raw.
    CLEAR lv_why.
    IF ls_raw-bad = abap_false.
      READ TABLE gt_marc TRANSPORTING NO FIELDS
           WITH TABLE KEY matnr = ls_raw-matnr werks = p_wsrc.
      IF sy-subrc <> 0.
        lv_why = |material { ls_raw-matnr } is not extended to plant { p_wsrc }|.
      ELSEIF ls_raw-charg IS NOT INITIAL AND ls_raw-nobat = abap_false.
        READ TABLE lt_bat TRANSPORTING NO FIELDS
             WITH TABLE KEY matnr = ls_raw-matnr charg = ls_raw-charg.
        IF sy-subrc <> 0.
          lv_why = |batch { ls_raw-charg } of material { ls_raw-matnr } does not exist in | &&
                   |plant { p_wsrc }|.
        ENDIF.
      ENDIF.
    ENDIF.
    IF lv_why IS INITIAL.
      APPEND ls_raw TO lt_keep.
      CONTINUE.
    ENDIF.
    CLEAR ls_out.
    ls_out-matnr     = ls_raw-matnr.
    ls_out-charg     = ls_raw-charg.
    ls_out-charg_file = ls_raw-charg_file.                      " [v1.35]
    ls_out-punct_sub = ls_raw-punct.                            " [v1.35]
    ls_out-bwtar     = ls_raw-bwtar.
    ls_out-qty_input = ls_raw-menge.
    ls_out-meins     = ls_raw-meins.
    ls_out-status    = gc_st_skip.
    ls_out-message   = |Not in the source plant: { lv_why } - line not treated | &&
                       |(only the file items of the source plant)|.
    PERFORM f_add_log USING gc_msgid '061' 'W' CHANGING ls_out.
  ENDLOOP.
  gt_input_raw = lt_keep.
ENDFORM.
