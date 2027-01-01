# Key Findings

Clean 2018 cohort: `251,270` of `251,734` procurement line items (`183,545` cleared invoice items; `13,464` receipted consignment items).

## Key Findings

### 1. Most time goes into invoice clearing and payment blocks

- **What we found:** `183,545` cleared invoice items take `77.64` days median (`127.95` P90), vs `20.22` days for Consignment receipt (`13,464`) and `7.30` days for 2-way match (`253`). Top slow handoffs are `Record Invoice Receipt -> Clear Invoice` (`36.10` days median across `134,348` steps; `30.08` days on the clean `50,281`-item #1 path) and `Remove Payment Block -> Clear Invoice` (`26.39` days across `48,470` steps, `92.35` P90).
- **Why it matters:** Most cycle time sits in invoice settlement after the vendor sends the invoice, while PO creation to goods receipt takes `13.08` days median (`73,592` steps).
- **Next step:** Compare invoice-to-clearing waits against AP payment-run calendars and vendor credit terms to separate scheduled net days from queue delays.
- **Limit:** No vendor payment terms or SLAs exist in the log, so normal net-30 waiting cannot be separated from queues.

### 2. Payment-block delays shrink inside individual spend areas

- **What we found:** `Remove Payment Block` hits `23.58%` (`55,834` / `236,775`) of invoice items (`72.97%` Human, `27.03%` Batch). Overall in `3-way, invoice before GR` (`173,636` cleared), blocked items take `86.71` vs `72.72` days (`+13.99` days), but inside the `9` major spend areas (`>=500` items per group, covering `96.81%` of items), the gap drops to `-1.45` to `+8.05` days (`Sales`: `+1.11`d; `Packaging`: `+5.86`d; `CAPEX & SOCS`: `+0.01`d).
- **Why it matters:** `Packaging` (`51.71%` block share, `98.44`d baseline) and `Sales` (`24.53%` block share, `55.98`d baseline) drive `76.24%` of all blocks, so department mix caused most of the +14-day gap.
- **Next step:** Review why `Packaging` blocks `28.70%` of its invoice items and still adds `5.86` days inside the same area.
- **Limit:** We do not have vendor credit terms or block reason codes inside each area.

### 3. Order edits and invoice cancellations show wide gaps (with a post-clearance catch)

- **What we found:** `PO Modification (Price or Qty)` hits `10.53%` (`26,462` / `251,270`; `99.99–100%` Human) with a `+20.71`-day median gap (`95.62` vs `74.91`) in dominant 3-way. `Cancel Invoice Receipt` (`2.72%`, `6,446` / `236,775`) shows `+20.10`d (`3-way before GR`) and `+70.45`d (`3-way after GR`) gaps, but `867` of `5,930` (`14.6%`) cleared cases happened strictly after `last_clear_at`. `Cancel Goods Receipt` in `3-way after GR` (`206` cases) is `-20.82`d faster at the median (`58.90` vs `79.72`), yet P90 hits `366.20`d.
- **Why it matters:** Manual order edits and invoice cancellations match much longer wait times, while post-clearance cancellations show adjustments made after payment.
- **Next step:** Check why `Change Quantity` and `Change Price` are almost 100% manual (`99.99%` and `100.00%`) and audit the `867` post-clearance cancellations.
- **Limit:** Long orders also have more time to be edited, so a flag and a long wait together do not prove cause.

### 4. Service Entry Sheets cause most variant chaos; 2-way orders often invoice before PO

- **What we found:** Eligible cases (`251,270`) span `11,938` variants (`9,001` appear once; Top 10 = `59.55%`; `45` for `80%`). `Consignment` hits `80%` in `5` variants, while `3-way after GR` needs `1,186` because `5,597` items with `Record Service Entry Sheet` (`164,478` events) create `3,441` (`81.6%`) of its variants while adding just `+2.50` days (`81.61` vs `79.11`). In `2-way match` (`729` cases), `514` of `593` (`86.7%`) invoiced items have `Vendor creates invoice` before PO creation; rule checks flag `89` `Clearance after GR` cases, while `47,815` (`3-way before GR`) and `4,052` (`3-way after GR`) lack a needed timestamp (`Insufficient evidence`).
- **Why it matters:** Repeated service receipts split orders into thousands of paths without adding big delays, whereas `2-way match` orders frequently follow incoming vendor invoices.
- **Next step:** Collapse repeated service entry sheet loops in workflow monitoring and check approval rules for the `514` pre-PO `2-way match` invoices and `89` flagged cases.
- **Limit:** Timestamps cannot show whether a `2-way match` order had verbal pre-approval, and missing milestones leave `51,867` cases without enough timing proof.

### 5. Key vendor targets and a Consignment denominator trap

- **What we found:** Top exception targets are `vendorID_0136` (`14,470` items, `46.75%` blocks, `126.22`d), `vendorID_0197` (`3,055` items, `69.56%` PO edits, `157.01`d), and `vendorID_0524` (`1,910` items, `62.46%` blocks). Meanwhile, `vendorID_0188` (`3,592` items) is `97.0%` Consignment (`3,484` items), so its `46.30%` block rate comes from `50 / 108` invoice items (`34` cleared).
- **Why it matters:** Reporting block rates without the invoice-eligible denominator makes consignment-heavy vendors look worse than they are.
- **Next step:** Review master-data and price tolerances with `vendorID_0197`, `vendorID_0136`, and `vendorID_0524`, and show both counts and denominators on vendor scorecards.
- **Limit:** Anonymized vendor IDs lack spend totals, so item counts do not show money value.

## Management Review

| ID | Finding | Scope | Key Numbers | Next Question | Team | Limit |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `1` | Invoice clearing & block handoffs | `183,545` cleared invoice items | `77.64`d median (`127.95`d P90); `Record Invoice Receipt -> Clear Invoice` `36.10`d | Are clearing waits net terms or AP payment queues? | Accounts Payable | No payment terms or SLAs in log. |
| `2` | Spend-area mix behind block gap | `173,636` cleared dominant 3-way | Overall `+13.99`d gap shrinks to `-1.45`d to `+8.05`d inside `9` major areas (`96.81%`) | Why does `Packaging` block `28.70%` of invoice items? | Procurement Ops & AP | No vendor terms or block codes in log. |
| `3` | PO edits & invoice cancellations | `251,270` / `236,775` / `250,541` eligible | PO edits `10.53%` (`+20.71`d gap); `Cancel Invoice Receipt` `2.72%` (`867` after clear) | Why are edits 99.99–100% manual and why cancel post-clear? | Category Leads & AP | Flag and long wait together do not prove cause. |
| `4` | Service receipts & 2-way timing | `251,270` eligible; `729` `2-way match` | `3,441` of `4,218` variants from `5,597` Service Entry Sheet items; `514`/`593` `2-way` pre-PO invoices; `89` flags | Should we collapse Service Entry Sheet loops and audit `2-way` approvals? | Process Controls | `51,867` cases lack a rule milestone timestamp. |
| `5` | Vendor targets & denominator trap | `1,975` known vendors | `vendorID_0197` `69.56%` edits (`157.01`d); `vendorID_0188` `97%` Consignment (`50`/`108` blocks) | Do pricing tolerances need updates for top-exception vendors? | Vendor Management | Anonymized vendors lack spend value totals. |

## Limits

- No vendor payment terms or SLAs exist in `purchases.xes`, so normal credit waits cannot be separated from late payments.
- Measured gaps show observed patterns only; they do not prove cause or indicate fraud.
- Post-clearance events affect duration context: `867` of `5,930` (`14.6%`) cleared cases with `Cancel Invoice Receipt` happened after `last_clear_at`.
- Missing fields and timestamp ties affect subsets: `3,289` blank spend areas mapped to `Unknown`, `399,090` `NONE` resources, and `19,204` tied eligible cases.
