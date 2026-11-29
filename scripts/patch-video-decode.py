#!/usr/bin/env python3
"""Gate the pinned FFmpeg CLI's direct VideoToolbox decode path."""

from pathlib import Path
import sys


root = Path(sys.argv[1])


def patch(relative_path, *changes):
    source = root / relative_path
    text = source.read_text()
    for old, new in changes:
        if text.count(old) != 1:
            raise SystemExit(f"Unexpected FFmpeg source in {relative_path}: {old!r}")
        text = text.replace(old, new, 1)
    source.write_text(text)


patch("libavcodec/avcodec.h",
    ("#define AV_HWACCEL_FLAG_UNSAFE_OUTPUT (1 << 3)",
     """#define AV_HWACCEL_FLAG_UNSAFE_OUTPUT (1 << 3)

/* Setbeam's pinned helper option for relayed audience video. */
#define AV_HWACCEL_FLAG_SETBEAM_BT709 (1 << 4)"""),
)
patch("libavcodec/options_table.h",
    ('{"unsafe_output", "allow potentially unsafe hwaccel frame output that might require special care to process successfully",',
     '''{"setbeam_bt709", "require explicit square-pixel 8-bit BT.709 video-range input for VideoToolbox", 0, AV_OPT_TYPE_CONST, {.i64 = AV_HWACCEL_FLAG_SETBEAM_BT709 }, INT_MIN, INT_MAX, V|D, .unit = "hwaccel_flags"},
{"unsafe_output", "allow potentially unsafe hwaccel frame output that might require special care to process successfully",'''),
)
patch("libavcodec/videotoolbox.c",
    ("""                        avctx->codec_id == AV_CODEC_ID_HEVC
                        || avctx->codec_id == AV_CODEC_ID_PRORES
                        || avctx->codec_id == AV_CODEC_ID_PRORES_RAW""",
     """                        !(avctx->hwaccel_flags & AV_HWACCEL_FLAG_SETBEAM_BT709) &&
                        (avctx->codec_id == AV_CODEC_ID_HEVC
                         || avctx->codec_id == AV_CODEC_ID_PRORES
                         || avctx->codec_id == AV_CODEC_ID_PRORES_RAW)"""),
    ("    if (!frame->buf[0] || frame->data[3]) {",
     """    if ((avctx->hwaccel_flags & AV_HWACCEL_FLAG_SETBEAM_BT709) &&
        pixel_format != kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange) {
        av_log(avctx, AV_LOG_ERROR, "VideoToolbox did not return video-range NV12.\\n");
        return AVERROR_INVALIDDATA;
    }

    if (!frame->buf[0] || frame->data[3]) {"""),
    ("int ff_videotoolbox_common_end_frame(AVCodecContext *avctx, AVFrame *frame)",
     """static bool setbeam_bt709_vui(const H2645VUI *vui)
{
    return vui->aspect_ratio_info_present_flag &&
           vui->sar.num > 0 && vui->sar.num == vui->sar.den &&
           vui->video_signal_type_present_flag && !vui->video_full_range_flag &&
           vui->colour_description_present_flag &&
           vui->colour_primaries == AVCOL_PRI_BT709 &&
           vui->transfer_characteristics == AVCOL_TRC_BT709 &&
           vui->matrix_coeffs == AVCOL_SPC_BT709;
}

/* Check the SPS used by this picture. Decoders can supply a default range
 * or retain tags from an earlier SPS when a new SPS omits them. */
static bool setbeam_bt709_picture(const AVCodecContext *avctx)
{
    if (avctx->codec_id == AV_CODEC_ID_H264) {
        const H264Context *h = avctx->priv_data;
        const SPS *sps = h->ps.sps;
        return sps && sps->frame_mbs_only_flag && sps->chroma_format_idc == 1 &&
               sps->bit_depth_luma == 8 && sps->bit_depth_chroma == 8 &&
               setbeam_bt709_vui(&sps->vui);
    }
    if (avctx->codec_id == AV_CODEC_ID_HEVC) {
        const HEVCContext *h = avctx->priv_data;
        const HEVCSPS *sps = h->pps ? h->pps->sps : NULL;
        return sps && !sps->vui.field_seq_flag && sps->chroma_format_idc == 1 &&
               sps->bit_depth == 8 && sps->bit_depth_chroma == 8 &&
               setbeam_bt709_vui(&sps->vui.common);
    }
    return false;
}

int ff_videotoolbox_common_end_frame(AVCodecContext *avctx, AVFrame *frame)"""),
    ("    if (vtctx->reconfig_needed == true) {",
     """    if ((avctx->hwaccel_flags & AV_HWACCEL_FLAG_SETBEAM_BT709) &&
        !setbeam_bt709_picture(avctx)) {
        av_log(avctx, AV_LOG_ERROR, "VideoToolbox input SPS is outside the Setbeam BT.709 contract.\\n");
        return AVERROR_INVALIDDATA;
    }

    if (vtctx->reconfig_needed == true) {"""),
)
patch("fftools/ffmpeg_dec.c",
    ("    enum AVPixelFormat  hwaccel_output_format;\n",
     "    enum AVPixelFormat  hwaccel_output_format;\n    int                 setbeam_video_started;\n"),
    ("    if (pkt) {\n        FrameData *fd = packet_data(pkt);",
     """    // A reader can join a live stream in the middle of a GOP.
    if (pkt && dp->hwaccel_output_format == AV_PIX_FMT_VIDEOTOOLBOX &&
        !dp->setbeam_video_started && pkt->size > 0) {
        if (!(pkt->flags & AV_PKT_FLAG_KEY) || (pkt->flags & AV_PKT_FLAG_CORRUPT))
            return 0;
        dp->setbeam_video_started = 1;
    }

    if (pkt) {
        FrameData *fd = packet_data(pkt);"""),
    ("        if (frame->decode_error_flags || (frame->flags & AV_FRAME_FLAG_CORRUPT)) {",
     """        // Direct encode bypasses Setbeam's software scale/format filter.
        if (dp->hwaccel_output_format == AV_PIX_FMT_VIDEOTOOLBOX) {
            const AVHWFramesContext *hw = frame->hw_frames_ctx ?
                (const AVHWFramesContext *)frame->hw_frames_ctx->data : NULL;
            if (frame->format != AV_PIX_FMT_VIDEOTOOLBOX || !hw ||
                hw->sw_format != AV_PIX_FMT_NV12 || (frame->width & 1) || (frame->height & 1)) {
                av_log(dp, AV_LOG_ERROR, "Unsupported direct VideoToolbox frame; use the software path.\\n");
                return AVERROR_INVALIDDATA;
            }
            if ((dec->hwaccel_flags & AV_HWACCEL_FLAG_SETBEAM_BT709) &&
                (frame->width <= 0 || frame->height <= 0 ||
                 frame->sample_aspect_ratio.num <= 0 ||
                 frame->sample_aspect_ratio.num != frame->sample_aspect_ratio.den ||
                 frame->color_range != AVCOL_RANGE_MPEG ||
                 frame->colorspace != AVCOL_SPC_BT709 ||
                 frame->color_primaries != AVCOL_PRI_BT709 ||
                 frame->color_trc != AVCOL_TRC_BT709 ||
                 (frame->flags & AV_FRAME_FLAG_INTERLACED) ||
                 av_frame_get_side_data(frame, AV_FRAME_DATA_MASTERING_DISPLAY_METADATA) ||
                 av_frame_get_side_data(frame, AV_FRAME_DATA_CONTENT_LIGHT_LEVEL) ||
                 av_frame_get_side_data(frame, AV_FRAME_DATA_DYNAMIC_HDR_PLUS) ||
                 av_frame_get_side_data(frame, AV_FRAME_DATA_DYNAMIC_HDR_VIVID) ||
                 av_frame_get_side_data(frame, AV_FRAME_DATA_DOVI_RPU_BUFFER) ||
                 av_frame_get_side_data(frame, AV_FRAME_DATA_DOVI_METADATA))) {
                av_log(dp, AV_LOG_ERROR, "Decoded VideoToolbox frame is outside the Setbeam BT.709 contract.\\n");
                return AVERROR_INVALIDDATA;
            }
        }

        if (frame->decode_error_flags || (frame->flags & AV_FRAME_FLAG_CORRUPT)) {"""),
    ("            avcodec_flush_buffers(dp->dec_ctx);",
     "            avcodec_flush_buffers(dp->dec_ctx);\n            dp->setbeam_video_started = 0;"),
)
