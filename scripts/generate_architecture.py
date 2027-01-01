"""Generate the ProcureAtlas system architecture diagram."""

from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyArrowPatch, FancyBboxPatch


REPO_ROOT = Path(__file__).resolve().parents[1]
OUTPUT_PATH = REPO_ROOT / "docs" / "system_architecture.png"

COLORS = {
    "bg": "#FFFFFF",
    "ink": "#1E293B",
    "muted": "#475569",
    "arrow": "#334155",
    "pg_bg": "#FAFBFD",
    "pg_border": "#64748B",
    "blue_bg": "#F0F7FB",
    "blue_border": "#1D6FA5",
    "blue_title": "#0F4C75",
    "teal_bg": "#EEF8F4",
    "teal_border": "#137A56",
    "teal_title": "#0B533A",
    "purple_bg": "#F5F3FC",
    "purple_border": "#5038A8",
    "purple_title": "#332078",
    "orange_bg": "#FDF8EB",
    "orange_border": "#A65F08",
    "orange_title": "#754103",
    "card_bg": "#FFFFFF",
    "planned_bg": "#FFFDF7",
    "planned_border": "#B45309",
    "accent_teal": "#0F766E",
    "accent_amber": "#D97706",
    "accent_purple": "#6D28D9",
}


def draw_box(ax, x, y, w, h, facecolor="#FFFFFF", edgecolor="#CBD5E1", lw=1.4, radius=1.2, linestyle="-", zorder=2):
    patch = FancyBboxPatch(
        (x, y),
        w,
        h,
        boxstyle=f"round,pad=0,rounding_size={radius}",
        facecolor=facecolor,
        edgecolor=edgecolor,
        linewidth=lw,
        linestyle=linestyle,
        zorder=zorder,
    )
    ax.add_patch(patch)


def draw_arrow(ax, points, color=COLORS["arrow"], lw=1.6, linestyle="-", head=10, zorder=5):
    if len(points) > 2:
        ax.plot([p[0] for p in points[:-1]], [p[1] for p in points[:-1]], color=color, lw=lw, ls=linestyle, solid_capstyle="round", zorder=zorder)
    arrow = FancyArrowPatch(
        points[-2],
        points[-1],
        arrowstyle=f"-|>,head_length={head * 0.55},head_width={head * 0.35}",
        color=color,
        linewidth=lw,
        linestyle=linestyle,
        zorder=zorder,
    )
    ax.add_patch(arrow)


def draw_pill(ax, x, y, w, h, label, bg, border, text_color=COLORS["ink"], fontsize=8.0, zorder=4):
    draw_box(ax, x, y, w, h, facecolor=bg, edgecolor=border, lw=1.0, radius=0.7, zorder=zorder)
    ax.text(x + w / 2, y + h / 2, label, ha="center", va="center", fontsize=fontsize, fontweight="bold", color=text_color, zorder=zorder + 1)


def draw_section_a(ax):
    draw_box(ax, 2.0, 5.0, 32.0, 75.0, COLORS["blue_bg"], COLORS["blue_border"], lw=2.0, radius=1.8, zorder=1)
    ax.text(18.0, 77.0, "Data Source & Preparation", ha="center", va="center", fontsize=11.6, fontweight="bold", color=COLORS["blue_title"])

    # Source log card
    draw_box(ax, 3.8, 61.5, 28.4, 11.0, COLORS["card_bg"], COLORS["blue_border"], lw=1.2, radius=1.1, zorder=2)
    ax.text(18.0, 68.8, "BPI Challenge 2019 Event Log", ha="center", va="center", fontsize=9.8, fontweight="bold", color=COLORS["ink"])
    ax.text(18.0, 64.6, "Procurement traces (purchases.xes)", ha="center", va="center", fontsize=8.3, color=COLORS["muted"])

    draw_arrow(ax, [(18.0, 61.5), (18.0, 56.5)], color=COLORS["blue_border"])

    # Extraction card
    draw_box(ax, 3.8, 44.0, 28.4, 12.5, COLORS["card_bg"], COLORS["blue_border"], lw=1.2, radius=1.1, zorder=2)
    ax.text(18.0, 53.3, "Python XES Extraction", ha="center", va="center", fontsize=9.8, fontweight="bold", color=COLORS["ink"])
    ax.text(18.0, 48.0, "Stream XML traces &\nsplit item / event grains", ha="center", va="center", fontsize=8.2, color=COLORS["muted"])

    draw_arrow(ax, [(18.0, 44.0), (18.0, 39.2)], color=COLORS["blue_border"])

    # Prepared CSVs
    draw_box(ax, 3.8, 24.4, 28.4, 14.8, COLORS["card_bg"], COLORS["blue_border"], lw=1.2, radius=1.1, zorder=2)
    ax.text(18.0, 36.7, "Prepared CSVs (Split Grain)", ha="center", va="center", fontsize=9.6, fontweight="bold", color=COLORS["ink"])
    draw_pill(ax, 5.0, 26.4, 12.1, 7.2, "items_raw.csv\n(item grain)", "#E0F2FE", COLORS["blue_border"], COLORS["blue_title"], fontsize=8.1)
    draw_pill(ax, 18.9, 26.4, 12.1, 7.2, "events_raw.csv\n(event grain)", "#E0F2FE", COLORS["blue_border"], COLORS["blue_title"], fontsize=8.1)

    # Pre-load data quality validation (reads CSVs only)
    draw_arrow(ax, [(18.0, 24.4), (18.0, 19.6)], color=COLORS["blue_border"], linestyle="--")
    ax.text(18.8, 22.0, "reads CSVs", ha="left", va="center", fontsize=7.6, color=COLORS["blue_title"], style="italic")

    draw_box(ax, 3.8, 7.2, 28.4, 12.4, "#F8FBFE", COLORS["blue_border"], lw=1.1, radius=1.1, linestyle="--", zorder=2)
    ax.text(18.0, 16.9, "Pre-Load Data Quality Validation", ha="center", va="center", fontsize=8.4, fontweight="bold", color=COLORS["blue_title"])
    ax.text(18.0, 13.2, "Integrity, format & schema checks", ha="center", va="center", fontsize=8.1, color=COLORS["ink"])
    ax.text(18.0, 9.7, "Outputs data_quality_summary.csv", ha="center", va="center", fontsize=7.9, color=COLORS["muted"], style="italic")


def draw_section_b(ax):
    draw_box(ax, 39.0, 7.0, 54.0, 67.0, COLORS["teal_bg"], COLORS["teal_border"], lw=1.8, radius=1.5, zorder=2)
    ax.text(66.0, 71.2, "PostgreSQL Data Model", ha="center", va="center", fontsize=12.6, fontweight="bold", color=COLORS["teal_title"])

    # Shared Staging card
    draw_box(ax, 40.6, 48.0, 12.6, 19.0, COLORS["card_bg"], COLORS["teal_border"], lw=1.2, radius=1.0, zorder=3)
    ax.text(46.9, 64.5, "Staging Tables", ha="center", va="center", fontsize=8.8, fontweight="bold", color=COLORS["ink"])
    draw_pill(ax, 41.7, 56.5, 10.4, 5.2, "raw_items\n(TEXT)", "#E6F6F0", COLORS["teal_border"], COLORS["teal_title"], fontsize=8.0)
    draw_pill(ax, 41.7, 49.6, 10.4, 5.2, "raw_events\n(TEXT)", "#E6F6F0", COLORS["teal_border"], COLORS["teal_title"], fontsize=8.0)

    # Typed tables: cases and events
    draw_box(ax, 56.2, 51.5, 15.6, 15.5, COLORS["card_bg"], COLORS["teal_border"], lw=1.3, radius=1.0, zorder=3)
    ax.text(64.0, 64.5, "cases", ha="center", va="center", fontsize=10.4, fontweight="bold", color=COLORS["teal_title"])
    ax.text(64.0, 61.1, "Purchase-item grain", ha="center", va="center", fontsize=7.6, fontweight="bold", color=COLORS["muted"])
    ax.text(64.0, 55.6, "PK: case_id\nCategory, vendor\n& spend attributes", ha="center", va="center", fontsize=7.4, color=COLORS["ink"])

    draw_box(ax, 56.2, 24.5, 15.6, 16.5, COLORS["card_bg"], COLORS["teal_border"], lw=1.3, radius=1.0, zorder=3)
    ax.text(64.0, 38.6, "events", ha="center", va="center", fontsize=10.4, fontweight="bold", color=COLORS["teal_title"])
    ax.text(64.0, 35.2, "Event grain", ha="center", va="center", fontsize=7.6, fontweight="bold", color=COLORS["muted"])
    ax.text(64.0, 29.4, "FK: case_id\nActivity, timestamp\n& resource type", ha="center", va="center", fontsize=7.4, color=COLORS["ink"])

    # 1:N relation between cases and events
    draw_arrow(ax, [(64.0, 51.5), (64.0, 41.0)], color=COLORS["teal_title"], lw=1.5, head=9)
    ax.text(64.7, 46.2, "1 : N\n(case_id)", ha="left", va="center", fontsize=7.5, fontweight="bold", color=COLORS["teal_title"])

    # Derived Core Tables: case_metrics and transitions
    draw_box(ax, 75.8, 51.5, 15.6, 15.5, COLORS["card_bg"], COLORS["teal_border"], lw=1.3, radius=1.0, zorder=3)
    ax.text(83.6, 64.5, "case_metrics", ha="center", va="center", fontsize=10.0, fontweight="bold", color=COLORS["teal_title"])
    ax.text(83.6, 61.1, "Purchase-item grain", ha="center", va="center", fontsize=7.6, fontweight="bold", color=COLORS["muted"])
    ax.text(83.6, 55.6, "Milestones, rules,\neligibility, lifetime\n& window flags", ha="center", va="center", fontsize=7.2, color=COLORS["ink"])

    draw_box(ax, 75.8, 24.5, 15.6, 16.5, COLORS["card_bg"], COLORS["teal_border"], lw=1.3, radius=1.0, zorder=3)
    ax.text(83.6, 38.6, "transitions", ha="center", va="center", fontsize=10.0, fontweight="bold", color=COLORS["teal_title"])
    ax.text(83.6, 35.2, "Transition grain", ha="center", va="center", fontsize=7.6, fontweight="bold", color=COLORS["muted"])
    ax.text(83.6, 29.4, "Adjacent pairs,\nelapsed duration &\ntie certainty mask", ha="center", va="center", fontsize=7.2, color=COLORS["ink"])

    # Staging -> Typed arrows
    draw_arrow(ax, [(53.2, 59.1), (56.2, 59.1)], color=COLORS["teal_border"], lw=1.4, head=8)
    draw_arrow(ax, [(46.9, 48.0), (46.9, 32.8), (56.2, 32.8)], color=COLORS["teal_border"], lw=1.4, head=8)

    # Typed -> Derived arrows showing exact table lineage
    draw_arrow(ax, [(71.8, 59.2), (75.8, 59.2)], color=COLORS["teal_border"], lw=1.4, head=8)
    draw_arrow(ax, [(71.8, 34.8), (73.8, 34.8), (73.8, 55.4), (75.8, 55.4)], color=COLORS["teal_border"], lw=1.3, head=7)
    draw_arrow(ax, [(71.8, 31.0), (75.8, 31.0)], color=COLORS["teal_border"], lw=1.4, head=8)
    draw_arrow(ax, [(83.6, 51.5), (83.6, 41.0)], color=COLORS["teal_title"], lw=1.4, head=8)
    ax.text(84.4, 46.2, "eligibility", ha="left", va="center", fontsize=7.5, color=COLORS["muted"], style="italic")

    # Validation & Reconciliation supporting panel
    draw_box(ax, 40.6, 8.8, 50.8, 11.4, "#F8FCFA", COLORS["teal_border"], lw=1.0, radius=1.0, linestyle="--", zorder=3)
    ax.text(66.0, 16.6, "Validation & Reconciliation — 23 SQL checks", ha="center", va="center", fontsize=9.1, fontweight="bold", color=COLORS["teal_title"])
    ax.text(66.0, 11.9, "Verifies parity, transitions, flags & views (TEMP TABLE checks)", ha="center", va="center", fontsize=7.9, color=COLORS["muted"])


def draw_variant_illustration(ax, x, y, w, h):
    gap = 0.55
    sx = x + 0.55
    # Top path widths sum cleanly inside w = 15.2
    top_specs = [("PO", 2.4), ("GR", 2.4), ("IR", 2.4), ("Clear", 3.4)]
    cx = sx
    for idx, (lbl, pw) in enumerate(top_specs):
        draw_pill(ax, cx, y + h * 0.57, pw, 2.2, lbl, "#EDE9FE", COLORS["purple_border"], fontsize=5.8)
        if idx < len(top_specs) - 1:
            draw_arrow(ax, [(cx + pw, y + h * 0.57 + 1.1), (cx + pw + gap, y + h * 0.57 + 1.1)], color=COLORS["purple_border"], lw=0.85, head=4.5)
        cx += pw + gap

    bot_specs = [
        ("PO", 2.4, "#FFFFFF", COLORS["purple_border"]),
        ("SES", 2.8, "#FEF3C7", "#B45309"),
        ("IR", 2.2, "#FFFFFF", COLORS["purple_border"]),
        ("Clear", 3.2, "#FFFFFF", COLORS["purple_border"]),
    ]
    cx = sx
    for idx, (lbl, pw, bg, brd) in enumerate(bot_specs):
        draw_pill(ax, cx, y + h * 0.13, pw, 2.2, lbl, bg, brd, fontsize=5.7)
        if idx < len(bot_specs) - 1:
            draw_arrow(ax, [(cx + pw, y + h * 0.13 + 1.1), (cx + pw + gap, y + h * 0.13 + 1.1)], color=COLORS["muted"], lw=0.85, head=4.5)
        cx += pw + gap


def draw_timeline_illustration(ax, x, y, w, h):
    my = y + h * 0.42
    xs = [x + 1.6, x + 5.6, x + 9.6, x + 13.6]
    ax.plot([xs[0], xs[-1]], [my, my], color=COLORS["purple_border"], lw=1.5, zorder=4)
    for mx, lbl in zip(xs, ["PO", "GR", "IR", "Clear"]):
        ax.plot(mx, my, marker="o", markersize=4.4, color=COLORS["accent_purple"], zorder=5)
        ax.text(mx, my - 1.4, lbl, ha="center", va="top", fontsize=6.3, color=COLORS["ink"], fontweight="bold")
    by = my + 1.8
    ax.plot([xs[0], xs[0], xs[-1], xs[-1]], [my + 0.5, by, by, my + 0.5], color=COLORS["accent_teal"], lw=1.1, zorder=4)
    ax.text((xs[0] + xs[-1]) / 2, by + 0.35, "Clearance span", ha="center", va="bottom", fontsize=6.1, color=COLORS["accent_teal"], fontweight="bold")
    ax.plot([xs[2], xs[3]], [my + 0.85, my + 0.85], color=COLORS["accent_amber"], lw=2.3, zorder=4)


def draw_exception_illustration(ax, x, y, w, h):
    my = y + h * 0.44
    x0, x1, x2 = x + 1.4, x + 10.2, x + 13.9
    ax.plot([x0, x2], [my, my], color=COLORS["muted"], lw=1.1, zorder=3)
    draw_box(ax, x0, my - 1.05, x1 - x0, 2.1, "#EDE9FE", COLORS["purple_border"], lw=1.0, radius=0.3, zorder=3)
    ax.plot([x0 + 2.8, x0 + 6.0], [my, my], marker="D", ls="none", markersize=3.8, color=COLORS["accent_purple"], zorder=5)
    ax.plot(x + 12.4, my, marker="D", markersize=3.8, color=COLORS["accent_amber"], zorder=5)
    ax.text(x0, my - 2.05, "PO", ha="center", va="center", fontsize=6.2, color=COLORS["ink"])
    ax.text(x1, my - 2.05, "Clear", ha="center", va="center", fontsize=6.2, color=COLORS["ink"])
    ax.text((x0 + x1) / 2, my + 1.75, "[PO, Clear)", ha="center", va="bottom", fontsize=6.2, fontweight="bold", color=COLORS["purple_title"])
    ax.text(x + 12.4, my + 1.75, "Post", ha="center", va="bottom", fontsize=6.1, color=COLORS["accent_amber"], fontweight="bold")


def draw_vendor_illustration(ax, x, y, w, h):
    # Schematic group comparison (no arbitrary numerical bar values)
    ax.text(x + w / 2, y + h * 0.82, "Overall vs. Subgroup", ha="center", va="center", fontsize=6.1, fontweight="bold", color=COLORS["purple_title"])
    rows = [
        (y + h * 0.46, "Area A", "#EDE9FE", COLORS["purple_border"]),
        (y + h * 0.14, "Area B", "#E6F6F0", COLORS["teal_border"]),
    ]
    for ry, lbl, fill, edge in rows:
        ax.text(x + 0.6, ry + 0.95, lbl, ha="left", va="center", fontsize=6.1, color=COLORS["ink"], fontweight="bold")
        draw_pill(ax, x + 5.1, ry, 4.0, 1.9, "With", fill, edge, fontsize=5.8)
        draw_pill(ax, x + 9.5, ry, 5.0, 1.9, "Without", "#FFFFFF", edge, fontsize=5.7)


def draw_section_c_and_views(ax):
    # SQL Analytics (Purple) inside PostgreSQL Boundary
    draw_box(ax, 97.5, 29.0, 42.5, 45.0, COLORS["purple_bg"], COLORS["purple_border"], lw=1.8, radius=1.5, zorder=2)
    ax.text(118.75, 71.2, "SQL Analytics", ha="center", va="center", fontsize=12.6, fontweight="bold", color=COLORS["purple_title"])

    cards = [
        (59.6, "Workflow Variants", "Paths & reach filter", draw_variant_illustration),
        (49.8, "Cycle-Time & Bottlenecks", "Clearance & step waits", draw_timeline_illustration),
        (40.0, "Exception Analysis", "Window vs. full history", draw_exception_illustration),
        (30.2, "Vendor & Spend Areas", "Denominators & strata", draw_vendor_illustration),
    ]
    for cy, title, sub, illu_fn in cards:
        draw_box(ax, 99.0, cy, 39.5, 8.6, COLORS["card_bg"], COLORS["purple_border"], lw=1.1, radius=1.0, zorder=3)
        ax.text(100.2, cy + 5.7, title, ha="left", va="center", fontsize=8.7, fontweight="bold", color=COLORS["ink"], zorder=4)
        ax.text(100.2, cy + 2.6, sub, ha="left", va="center", fontsize=7.6, color=COLORS["muted"], zorder=4)
        draw_box(ax, 122.4, cy + 0.65, 15.3, 7.3, "#FAF9FF", "#DDD6FE", lw=0.8, radius=0.6, zorder=3)
        illu_fn(ax, 122.4, cy + 0.65, 15.3, 7.3)

    # PostgreSQL Reporting Views (inside PostgreSQL Boundary)
    draw_box(ax, 97.5, 7.0, 42.5, 19.0, COLORS["teal_bg"], COLORS["teal_border"], lw=1.8, radius=1.5, zorder=2)
    ax.text(118.75, 23.4, "PostgreSQL Reporting Views", ha="center", va="center", fontsize=11.6, fontweight="bold", color=COLORS["teal_title"])

    draw_box(ax, 99.0, 8.6, 39.5, 12.6, COLORS["card_bg"], COLORS["teal_border"], lw=1.1, radius=1.0, zorder=3)
    ax.text(118.75, 18.8, "Detail views:  bi_items  |  bi_events  |  bi_transitions", ha="center", va="center", fontsize=7.8, fontweight="bold", color=COLORS["teal_title"])
    ax.text(118.75, 15.0, "Fixed-scope summaries:  bi_ref_variant_coverage", ha="center", va="center", fontsize=7.6, fontweight="bold", color=COLORS["ink"])
    ax.text(118.75, 12.4, "bi_ref_within_area_gap", ha="center", va="center", fontsize=7.6, fontweight="bold", color=COLORS["ink"])
    ax.text(118.75, 9.7, "Queries events, case_metrics & transitions directly", ha="center", va="center", fontsize=7.4, color=COLORS["muted"], style="italic")


def draw_section_d(ax):
    draw_box(ax, 146.0, 5.0, 32.0, 75.0, COLORS["orange_bg"], COLORS["orange_border"], lw=2.0, radius=1.8, zorder=1)
    ax.text(162.0, 77.0, "Outputs & Reporting", ha="center", va="center", fontsize=12.6, fontweight="bold", color=COLORS["orange_title"])

    # Path 1: CSV results -> Business findings
    draw_box(ax, 147.8, 54.5, 28.4, 15.0, COLORS["card_bg"], COLORS["orange_border"], lw=1.3, radius=1.1, zorder=2)
    ax.text(162.0, 65.8, "CSV Results", ha="center", va="center", fontsize=10.4, fontweight="bold", color=COLORS["ink"])
    ax.text(162.0, 61.5, "results/tables/*.csv", ha="center", va="center", fontsize=8.8, fontweight="bold", color=COLORS["orange_title"])
    ax.text(162.0, 57.5, "Variant, timing, exception & vendor tables", ha="center", va="center", fontsize=7.6, color=COLORS["muted"])

    draw_arrow(ax, [(162.0, 54.5), (162.0, 48.8)], color=COLORS["orange_border"], lw=1.6)

    draw_box(ax, 147.8, 35.5, 28.4, 13.3, COLORS["card_bg"], COLORS["orange_border"], lw=1.3, radius=1.1, zorder=2)
    ax.text(162.0, 45.2, "Business Findings", ha="center", va="center", fontsize=10.2, fontweight="bold", color=COLORS["ink"])
    ax.text(162.0, 41.3, "docs/findings.md  &  README.md", ha="center", va="center", fontsize=8.2, color=COLORS["orange_title"])
    ax.text(162.0, 38.0, "Operational insights & limitations", ha="center", va="center", fontsize=7.6, color=COLORS["muted"])

    ax.plot([149.0, 175.0], [29.8, 29.8], color="#E2C89D", lw=1.2, linestyle=":", zorder=2)

    # Path 2: Power BI Dashboard (Planned)
    draw_box(ax, 147.8, 9.5, 28.4, 15.0, COLORS["planned_bg"], COLORS["planned_border"], lw=1.4, radius=1.2, linestyle="--", zorder=2)
    ax.text(162.0, 19.2, "Power BI Dashboard (Planned)", ha="center", va="center", fontsize=9.8, fontweight="bold", color=COLORS["planned_border"])
    ax.text(162.0, 14.5, "Connects directly to PostgreSQL views", ha="center", va="center", fontsize=7.9, color=COLORS["ink"])
    ax.text(162.0, 11.6, "Dashboard build not yet implemented", ha="center", va="center", fontsize=7.6, color=COLORS["muted"], style="italic")


def draw_connecting_arrows(ax):
    # Prepared CSVs -> Staging Tables
    draw_arrow(ax, [(32.2, 31.8), (35.5, 31.8), (35.5, 57.5), (40.6, 57.5)], color=COLORS["arrow"], lw=1.7)

    # PostgreSQL Data Model output collector (combines events, case_metrics & transitions)
    collector_x = 94.8
    ax.plot([91.4, collector_x], [59.2, 59.2], color=COLORS["arrow"], lw=1.6, zorder=5)
    ax.plot([91.4, collector_x], [32.8, 32.8], color=COLORS["arrow"], lw=1.6, zorder=5)
    ax.plot([64.0, 64.0], [24.5, 22.0], color=COLORS["teal_title"], lw=1.6, zorder=5)
    ax.plot([64.0, collector_x], [22.0, 22.0], color=COLORS["teal_title"], lw=1.6, zorder=5)
    ax.plot([collector_x, collector_x], [16.5, 63.9], color=COLORS["arrow"], lw=1.6, zorder=5)

    # Branch 1 (upper): PG Model -> SQL Analytics cards
    for target_y in (63.9, 54.1, 44.3, 34.5):
        draw_arrow(ax, [(collector_x, target_y), (99.0, target_y)], color=COLORS["arrow"], lw=1.5)

    # Branch 2 (lower): PG Model -> Reporting Views
    draw_arrow(ax, [(collector_x, 16.5), (99.0, 16.5)], color=COLORS["teal_title"], lw=1.7)

    # SQL Analytics -> CSV Results
    out_bus_x = 141.6
    for sy in (63.9, 54.1, 44.3, 34.5):
        ax.plot([138.5, out_bus_x], [sy, sy], color=COLORS["arrow"], lw=1.5, zorder=5)
    ax.plot([out_bus_x, out_bus_x], [34.5, 63.9], color=COLORS["arrow"], lw=1.5, zorder=5)
    draw_arrow(ax, [(out_bus_x, 62.0), (147.8, 62.0)], color=COLORS["arrow"], lw=1.7)

    # Reporting Views -> Power BI Dashboard (Planned)
    draw_arrow(ax, [(138.5, 16.5), (147.8, 16.5)], color=COLORS["planned_border"], lw=1.7, linestyle="--")


def main():
    plt.rcParams["font.family"] = "sans-serif"
    plt.rcParams["font.sans-serif"] = ["DejaVu Sans", "Arial", "Helvetica"]

    fig, ax = plt.subplots(figsize=(20, 10), dpi=240)
    fig.patch.set_facecolor(COLORS["bg"])
    ax.set_facecolor(COLORS["bg"])
    ax.set_xlim(0, 180)
    ax.set_ylim(0, 90)
    ax.axis("off")

    ax.text(90.0, 85.2, "System Architecture", ha="center", va="center", fontsize=21.0, fontweight="bold", color=COLORS["ink"])

    # PostgreSQL Boundary enclosing Data Model, SQL Analytics, and Reporting Views
    draw_box(ax, 37.2, 5.0, 105.2, 75.0, COLORS["pg_bg"], COLORS["pg_border"], lw=1.8, radius=2.0, linestyle="--", zorder=0)
    ax.text(89.8, 77.2, "PostgreSQL Database Boundary", ha="center", va="center", fontsize=12.4, fontweight="bold", color=COLORS["muted"])

    draw_section_a(ax)
    draw_section_b(ax)
    draw_section_c_and_views(ax)
    draw_section_d(ax)
    draw_connecting_arrows(ax)

    OUTPUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(OUTPUT_PATH, dpi=240, bbox_inches="tight", pad_inches=0.25, facecolor=COLORS["bg"])
    plt.close(fig)
    print(f"Saved {OUTPUT_PATH}")


if __name__ == "__main__":
    main()
