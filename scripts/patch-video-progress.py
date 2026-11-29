#!/usr/bin/env python3
"""Report the pinned FFmpeg CLI's first video frame without speeding up steady reporting."""

from pathlib import Path
import sys


source = Path(sys.argv[1]) / "fftools/ffmpeg.c"
text = source.read_text()
changes = (
    ("static void print_report(int is_last_report, int64_t timer_start, int64_t cur_time, int64_t pts)",
     """static int64_t report_interval(int awaiting_video)
{
    return awaiting_video ? FFMIN(stats_period, 200000) : stats_period;
}

static void print_report(int is_last_report, int64_t timer_start, int64_t cur_time, int64_t pts,
                         int *awaiting_video)"""),
    ("(cur_time - last_time) < stats_period && !first_report",
     "(cur_time - last_time) < report_interval(*awaiting_video) && !first_report"),
    ("            uint64_t frame_number = atomic_load(&ost->packets_written);",
     """            uint64_t frame_number = atomic_load(&ost->packets_written);
            if (frame_number > 0)
                *awaiting_video = 0;"""),
    ("    int64_t timer_start, transcode_ts = 0;",
     """    int64_t timer_start, transcode_ts = 0;
    int awaiting_video = 0;

    // Report startup promptly when a caller observes video progress.
    if (progress_avio) {
        for (OutputStream *ost = ost_iter(NULL); ost; ost = ost_iter(ost)) {
            if (ost->type == AVMEDIA_TYPE_VIDEO) {
                awaiting_video = 1;
                break;
            }
        }
    }"""),
    ("sch_wait(sch, stats_period, &transcode_ts)", "sch_wait(sch, report_interval(awaiting_video), &transcode_ts)"),
    ("print_report(0, timer_start, cur_time, transcode_ts);", "print_report(0, timer_start, cur_time, transcode_ts, &awaiting_video);"),
    ("print_report(1, timer_start, av_gettime_relative(), transcode_ts);",
     "print_report(1, timer_start, av_gettime_relative(), transcode_ts, &awaiting_video);"),
)
for old, new in changes:
    if text.count(old) != 1:
        raise SystemExit(f"Unexpected FFmpeg progress source: {old!r}")
    text = text.replace(old, new, 1)
source.write_text(text)
