/*
 * Setbeam local playback bridge. MIT, like the rest of Setbeam.
 * Linked against the pinned LGPL FFmpeg runtime as a separate executable.
 * stdout is a framed binary stream; stderr is reserved for diagnostics.
 */
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/hwcontext.h>
#include <libavutil/imgutils.h>
#include <libavutil/pixdesc.h>
#include <libavutil/channel_layout.h>
#include <libswresample/swresample.h>
#include <libswscale/swscale.h>
#include "SetbeamPreviewIPC.h"
#include <CoreVideo/CoreVideo.h>
#include <errno.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sysexits.h>
#include <unistd.h>

enum { HEADER_BYTES = 64, VIDEO = 1, AUDIO = 2, STREAMS = 3, SURFACE = 4, SURFACE_STATUS = 5 };
static volatile sig_atomic_t stopping;
static void interrupted(int signal_number) { (void)signal_number; stopping = 1; }
static int interrupt_io(void *unused) { (void)unused; return stopping; }
static void le32(uint8_t *out, uint32_t value) { for (int i=0;i<4;i++) out[i]=(uint8_t)(value>>(8*i)); }
static void le64(uint8_t *out, int64_t value) { for (int i=0;i<8;i++) out[i]=(uint8_t)((uint64_t)value>>(8*i)); }
static int write_all(const uint8_t *data, size_t length) {
    while (length && !stopping) { ssize_t count=write(STDOUT_FILENO,data,length); if(count<=0)return -1; data+=count;length-=count; }
    return stopping ? -1 : 0;
}
static int record_header(int kind, int flags, int64_t pts, int64_t duration, int width, int height,
                         int channels, int rate, AVRational aspect, int matrix, size_t size) {
    uint8_t header[HEADER_BYTES]={ 'S','B','P','F',1,0,0,0 }; header[6]=(uint8_t)kind;
    le32(header+8,(uint32_t)size); le32(header+12,flags);le64(header+16,pts);le64(header+24,duration);
    le32(header+32,width);le32(header+36,height);le32(header+40,channels);le32(header+44,rate);
    le32(header+48,aspect.num);le32(header+52,aspect.den);le32(header+56,kind==VIDEO?1:kind==AUDIO?2:kind==SURFACE?3:0);le32(header+60,matrix);
    return write_all(header,sizeof(header));
}
static int record(int kind, int flags, int64_t pts, int64_t duration, int width, int height,
                  int channels, int rate, AVRational aspect, int matrix, const uint8_t *data, size_t size) {
    if(record_header(kind,flags,pts,duration,width,height,channels,rate,aspect,matrix,size)<0)return -1;
    return size?write_all(data,size):0;
}
// Each export spends one grant from the app's render budget. Keep the decoder
// buffer pinned until the imported CVPixelBuffer (including its renderers) lets go.
typedef struct {
    CVPixelBufferRef buffer;
    uint64_t ticket;
} SurfaceLease;

typedef struct {
    mach_port_t inbox;
    uint64_t nonce;
    bool enabled;
    SurfaceLease leases[SBPreviewSurfaceLimit];
    uint64_t grants[SBPreviewSurfaceLimit];
    unsigned grant_count;
} SurfaceTransport;

static int surface_status(uint32_t status, int64_t pts, int64_t duration, int width, int height) {
    return record_header(SURFACE_STATUS, status, pts, duration, width, height, 0, 0, (AVRational){0,1}, 0, 0);
}

static int service_surface_leases(SurfaceTransport *transport) {
    SBPreviewControl control;
    int result;
    while ((result = sb_preview_control_receive(STDIN_FILENO, &control)) > 0) {
        if (control.kind == SBPreviewGrant && control.ticket) {
            if (!transport->enabled) continue;
            if (transport->grant_count == SBPreviewSurfaceLimit) return AVERROR_INVALIDDATA;
            transport->grants[transport->grant_count++] = control.ticket;
        } else if (control.kind == SBPreviewRelease && control.ticket) {
            for (unsigned i = 0; i < SBPreviewSurfaceLimit; i++) {
                SurfaceLease *lease = &transport->leases[i];
                if (lease->ticket != control.ticket || !lease->buffer) continue;
                CVPixelBufferRelease(lease->buffer);
                // Core Video governs reuse after the renderer releases the
                // imported CVPixelBuffer. This is only the transport's pin.
                *lease = (SurfaceLease){0};
                break;
            }
        } else {
            return AVERROR_INVALIDDATA;
        }
    }
    return result < 0 ? AVERROR(EPIPE) : 0;
}

static int export_surface(SurfaceTransport *transport, CVPixelBufferRef buffer,
                          int flags, int64_t pts, int64_t duration, int width, int height,
                          AVRational aspect, int matrix) {
    IOSurfaceRef surface = CVPixelBufferGetIOSurface(buffer);
    SurfaceLease *slot = NULL;
    for (unsigned i = 0; i < SBPreviewSurfaceLimit; i++) {
        SurfaceLease *lease = &transport->leases[i];
        if (lease->buffer && CVPixelBufferGetIOSurface(lease->buffer) == surface)
            return surface_status(SBPreviewDemand, pts, duration, width, height);
        if (!lease->buffer && !slot) slot = lease;
    }
    // A stalled window or reader must not block decode or the PCM stream.
    if (!transport->grant_count || !slot) return surface_status(SBPreviewDemand, pts, duration, width, height);
    uint64_t ticket = transport->grants[0];
    mach_port_t right = IOSurfaceCreateMachPort(surface);
    if (!MACH_PORT_VALID(right)) return AVERROR(EIO);
    int result = sb_preview_send(transport->inbox, right, transport->nonce, ticket);
    sb_preview_release_port(right);
    if (result == MACH_SEND_TIMED_OUT) return surface_status(SBPreviewDemand, pts, duration, width, height);
    if (result != KERN_SUCCESS) return AVERROR(EPIPE);

    transport->grant_count--;
    memmove(transport->grants, transport->grants + 1, transport->grant_count * sizeof(ticket));
    *slot = (SurfaceLease){CVPixelBufferRetain(buffer), ticket};
    uint8_t marker[8];
    le64(marker, ticket);
    return record(SURFACE, flags, pts, duration, width, height, 0, 0, aspect, matrix, marker, sizeof(marker));
}

static bool eligible_surface(const AVFrame *frame, int max_width, bool full) {
    int width = frame->width, height = frame->height;
    if (frame->format != AV_PIX_FMT_VIDEOTOOLBOX || !frame->data[3] ||
        (max_width > 0 && width > max_width) ||
        frame->crop_left || frame->crop_right || frame->crop_top || frame->crop_bottom) return false;
    CVPixelBufferRef buffer = (CVPixelBufferRef)frame->data[3];
    CGRect clean = CVImageBufferGetCleanRect(buffer);
    if (!CGRectEqualToRect(clean, CGRectMake(0, 0, width, height))) return false;
    OSType format = full ? kCVPixelFormatType_420YpCbCr8BiPlanarFullRange :
        kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
    return sb_preview_valid_surface(CVPixelBufferGetIOSurface(buffer), width, height, format);
}

static void close_surface_transport(SurfaceTransport *transport) {
    for (unsigned i = 0; i < SBPreviewSurfaceLimit; i++) {
        if (transport->leases[i].buffer) CVPixelBufferRelease(transport->leases[i].buffer);
    }
    sb_preview_release_port(transport->inbox);
}

typedef struct Decoder {
    AVCodecContext *codec;
    AVStream *stream;
    int index;
    int waiting_for_key;
    int64_t next_pts;
} Decoder;

static int is_8bit_420(enum AVPixelFormat format) {
    return format == AV_PIX_FMT_YUV420P || format == AV_PIX_FMT_YUVJ420P || format == AV_PIX_FMT_NV12;
}

static enum AVPixelFormat hardware_format(AVCodecContext *ctx, const enum AVPixelFormat *offered) {
    if (is_8bit_420(ctx->sw_pix_fmt) && !(ctx->width & 1) && !(ctx->height & 1)) {
        for (const enum AVPixelFormat *format = offered; *format != AV_PIX_FMT_NONE; format++) {
            if (*format == AV_PIX_FMT_VIDEOTOOLBOX)
                return *format;
        }
    }
    // Let the owner restart with software if the live format changes.
    return AV_PIX_FMT_NONE;
}

static int open_decoder(AVFormatContext *input, enum AVMediaType type, Decoder *out, int prefer_hardware) {
    out->index=av_find_best_stream(input,type,-1,-1,NULL,0);
    if(out->index<0)return out->index;
    out->stream=input->streams[out->index];
    const AVCodec *codec=avcodec_find_decoder(out->stream->codecpar->codec_id);
    if(!codec)return AVERROR_DECODER_NOT_FOUND;
    out->codec=avcodec_alloc_context3(codec);
    if(!out->codec)return AVERROR(ENOMEM);
    int error=avcodec_parameters_to_context(out->codec,out->stream->codecpar);
    if(error<0)return error;
    out->codec->thread_count=2;
    out->codec->thread_type=FF_THREAD_SLICE;
    out->codec->pkt_timebase=out->stream->time_base;
    const AVCodecParameters *parameters = out->stream->codecpar;
    if (prefer_hardware && type == AVMEDIA_TYPE_VIDEO &&
        (parameters->codec_id == AV_CODEC_ID_H264 || parameters->codec_id == AV_CODEC_ID_HEVC) &&
        is_8bit_420(parameters->format) && parameters->width > 0 && parameters->height > 0 &&
        !(parameters->width & 1) && !(parameters->height & 1)) {
        error = av_hwdevice_ctx_create(&out->codec->hw_device_ctx, AV_HWDEVICE_TYPE_VIDEOTOOLBOX, NULL, NULL, 0);
        if (error < 0) return error;
        out->codec->get_format = hardware_format;
        out->waiting_for_key = 1;
    }
    return avcodec_open2(out->codec,codec,NULL);
}
static int64_t timestamp(Decoder *decoder, const AVFrame *frame, int64_t duration) {
    int64_t pts=frame->best_effort_timestamp;
    pts=pts==AV_NOPTS_VALUE?decoder->next_pts:av_rescale_q(pts,decoder->stream->time_base,AV_TIME_BASE_Q);
    decoder->next_pts=pts+duration;
    return pts;
}
int main(int argc,char **argv) {
    if(argc<2) { fprintf(stderr,"Usage: setbeam-preview URL [--videotoolbox] [--silent] [--width N] [--fps N]\n");return 2; }
    int silent=0,max_width=0,max_fps=0,prefer_hardware=0;
    SurfaceTransport transport = {0};
    for(int i=2;i<argc;i++) {
        if(!strcmp(argv[i],"--silent"))silent=1;
        else if(!strcmp(argv[i],"--videotoolbox"))prefer_hardware=1;
        else if(!strcmp(argv[i],"--iosurface")&&i+1<argc) {
            char *end;
            errno=0;
            transport.nonce=strtoull(argv[++i],&end,10);
            if(errno||*end||!transport.nonce)return 2;
            transport.enabled=true;
        }
        else if(!strcmp(argv[i],"--width")&&i+1<argc)max_width=atoi(argv[++i]);
        else if(!strcmp(argv[i],"--fps")&&i+1<argc)max_fps=atoi(argv[++i]);
        else { fprintf(stderr,"Invalid playback option\n");return 2; }
    }
    signal(SIGTERM,interrupted);signal(SIGINT,interrupted);signal(SIGPIPE,interrupted);
    av_log_set_level(AV_LOG_ERROR);avformat_network_init();
    AVFormatContext *input=avformat_alloc_context();
    if(!input)return 1;
    if (transport.enabled && !(transport.inbox = sb_preview_take_inbox())) {
        fputs("Local playback: private IOSurface inbox unavailable.\n", stderr);
        avformat_free_context(input);
        return 1;
    }
    input->interrupt_callback=(AVIOInterruptCB){interrupt_io,NULL};
    AVDictionary *options=NULL;
    av_dict_set(&options,"rtsp_transport","tcp",0);av_dict_set(&options,"rw_timeout","5000000",0);
    av_dict_set(&options,"analyzeduration","2000000",0);av_dict_set(&options,"probesize","1000000",0);
    av_dict_set(&options,"fpsprobesize","0",0);av_dict_set(&options,"max_ts_probe","0",0);
    int result=avformat_open_input(&input,argv[1],NULL,&options);av_dict_free(&options);
    const bool waiting_for_relay = result == AVERROR_HTTP_NOT_FOUND;
    Decoder video={.index=-1},audio={.index=-1};
    struct SwsContext *scale=NULL;SwrContext *resample=NULL;
    AVFrame *frame=av_frame_alloc(), *host=av_frame_alloc();AVPacket *packet=av_packet_alloc();
    uint8_t *pixels=NULL;int pixels_size=0;int64_t last_video=INT64_MIN,previous_video_pts=AV_NOPTS_VALUE,previous_video_duration=33333;
    AVChannelLayout audio_layout={0};int audio_rate=0,audio_format=-1,draining=0,reported_hardware=0;
    if(!frame||!host||!packet){result=AVERROR(ENOMEM);goto finish;}
    if(result<0)goto finish;
    if((result=avformat_find_stream_info(input,NULL))<0)goto finish;
    if((result=open_decoder(input,AVMEDIA_TYPE_VIDEO,&video,prefer_hardware))<0)goto finish;
    if(!silent) {
        int audio_result=open_decoder(input,AVMEDIA_TYPE_AUDIO,&audio,0);
        if(audio_result<0 && audio.index>=0) { result=audio_result;goto finish; }
    }
    result=record(STREAMS,audio.codec?1:0,0,0,0,0,0,0,(AVRational){0,1},0,NULL,0);
    if(result<0)goto finish;
    while(!stopping) {
        Decoder *decoder=NULL;
        if(!draining) {
            result=av_read_frame(input,packet);
            if(result==AVERROR_EOF)draining=1;
            else if(result<0)goto finish;
            else decoder=packet->stream_index==video.index?&video:packet->stream_index==audio.index?&audio:NULL;
        }
        if(draining) {
            decoder=draining==1?&video:draining==2?&audio:NULL;
            draining++;
            if(!decoder){result=AVERROR_EOF;break;}
        }
        if(!decoder||!decoder->codec){av_packet_unref(packet);continue;}
        if (!draining && decoder->waiting_for_key) {
            if (!(packet->flags & AV_PKT_FLAG_KEY) || (packet->flags & AV_PKT_FLAG_CORRUPT)) {
                av_packet_unref(packet);
                continue;
            }
            decoder->waiting_for_key = 0;
        }
        result=avcodec_send_packet(decoder->codec,draining?NULL:packet);av_packet_unref(packet);
        if(result<0)goto finish;
        for (;;) {
            // Retire old surfaces before taking a new frame from the decoder,
            // which can begin using one of those same surfaces again.
            if (transport.inbox) {
                result = service_surface_leases(&transport);
                if (result < 0) goto finish;
            }
            result = avcodec_receive_frame(decoder->codec, frame);
            if (result < 0) break;
            if(decoder==&video) {
                if (frame->format == AV_PIX_FMT_VIDEOTOOLBOX &&
                    (frame->decode_error_flags || (frame->flags & AV_FRAME_FLAG_CORRUPT))) {
                    result = AVERROR_INVALIDDATA;
                    goto finish;
                }
                AVRational cadence=av_guess_frame_rate(input,video.stream,frame);
                /* Decoder frame.duration is not necessarily in the RTSP packet
                 * time base. Actual presentation deltas are the reliable cadence. */
                int64_t duration=cadence.num>0?av_rescale_q(1,av_inv_q(cadence),AV_TIME_BASE_Q):previous_video_duration;
                /* Before the first RTCP sender report, RTSP can report its 90 kHz
                 * packet clock as the frame rate. Keep a sane estimate until actual
                 * PTS deltas establish cadence; never rewrite those source PTS. */
                if(duration<1000||duration>2000000)duration=previous_video_duration;
                int64_t pts=timestamp(decoder,frame,duration);
                if(previous_video_pts!=AV_NOPTS_VALUE&&pts>previous_video_pts&&pts-previous_video_pts<=2000000)duration=pts-previous_video_pts;
                previous_video_pts=pts;previous_video_duration=duration;decoder->next_pts=pts+duration;
                if(max_fps>0&&last_video!=INT64_MIN&&pts>=last_video&&pts-last_video<1000000/max_fps){av_frame_unref(frame);continue;}
                last_video=pts;
                const AVCodecParameters *metadata=video.stream->codecpar;
                enum AVColorRange range=frame->color_range==AVCOL_RANGE_UNSPECIFIED?metadata->color_range:frame->color_range;
                int use_surface = transport.enabled && eligible_surface(frame, max_width, range==AVCOL_RANGE_JPEG);
                if (transport.enabled && !use_surface) {
                    // The disable record follows all exports. Keep old leases
                    // pinned and send subsequent video as packed NV12.
                    transport.enabled = false;
                    transport.grant_count = 0;
                    result = surface_status(SBPreviewDisabled, 0, 0, 0, 0);
                    if (result < 0) goto finish;
                }
                if (!use_surface && frame->format == AV_PIX_FMT_VIDEOTOOLBOX) {
                    result = av_hwframe_map(host, frame, AV_HWFRAME_MAP_READ);
                    if (result < 0) {
                        av_frame_unref(host);
                        result = av_hwframe_transfer_data(host, frame, 0);
                    }
                    if (result < 0) goto finish;
                    if (!is_8bit_420(host->format)) { result = AVERROR_INVALIDDATA; goto finish; }
                    result = av_frame_copy_props(host, frame);
                    if (result < 0) goto finish;
                    av_frame_unref(frame);
                    av_frame_move_ref(frame, host);
                    if (!reported_hardware) {
                        fputs("Local playback: VideoToolbox video active.\n", stderr);
                        reported_hardware = 1;
                    }
                }
                int width=frame->width,height=frame->height;
                if(max_width>0&&width>max_width){height=(int)((int64_t)height*max_width/width);width=max_width;}
                width=(width+1)&~1;height=(height+1)&~1;
                if(width<2||height<2||width>8192||height>8192){result=AVERROR(EINVAL);goto finish;}
                range=frame->color_range==AVCOL_RANGE_UNSPECIFIED?metadata->color_range:frame->color_range;
                enum AVColorSpace colorspace=frame->colorspace==AVCOL_SPC_UNSPECIFIED?metadata->color_space:frame->colorspace;
                int full=range==AVCOL_RANGE_JPEG;
                int matrix=5,coefficient_id=SWS_CS_ITU601;
                if(colorspace==AVCOL_SPC_BT709){matrix=1;coefficient_id=SWS_CS_ITU709;}
                if(colorspace==AVCOL_SPC_SMPTE240M){matrix=7;coefficient_id=SWS_CS_SMPTE240M;}
                if(colorspace==AVCOL_SPC_BT2020_NCL){matrix=9;coefficient_id=SWS_CS_BT2020;}
                AVRational aspect=av_guess_sample_aspect_ratio(input,video.stream,frame);
                if(aspect.num<=0||aspect.den<=0)aspect=(AVRational){1,1};
                /* Keep display aspect when NV12 padding or thumbnail rounding changes raster aspect. */
                av_reduce(&aspect.num,&aspect.den,(int64_t)aspect.num*frame->width*height,
                          (int64_t)aspect.den*frame->height*width,65536);
                if(aspect.num<=0||aspect.den<=0)aspect=(AVRational){1,1};
                /* SBPF v1 puts AVColorPrimaries and AVColorTransferCharacteristic in unused video flag bytes. */
                enum AVColorPrimaries primaries=frame->color_primaries==AVCOL_PRI_UNSPECIFIED?metadata->color_primaries:frame->color_primaries;
                enum AVColorTransferCharacteristic transfer=frame->color_trc==AVCOL_TRC_UNSPECIFIED?metadata->color_trc:frame->color_trc;
                int flags=full | ((primaries & 255)<<8) | ((transfer & 255)<<16);
                if (use_surface) {
                    result = export_surface(&transport, (CVPixelBufferRef)frame->data[3],
                                            flags, pts, duration, width, height, aspect, matrix);
                    if (result < 0) goto finish;
                    av_frame_unref(frame);
                    continue;
                }
                if (frame->format == AV_PIX_FMT_NV12 && width == frame->width && height == frame->height &&
                    frame->linesize[0] == width && frame->linesize[1] == width && frame->data[0] && frame->data[1]) {
                    /* Packed NV12 already matches SBPF. The planes need not be adjacent in memory. */
                    size_t luma_size = (size_t)width * height;
                    size_t chroma_size = luma_size / 2;
                    result = record_header(VIDEO, flags, pts, duration, width, height, 0, 0, aspect, matrix, luma_size + chroma_size);
                    if (result >= 0) result = write_all(frame->data[0], luma_size);
                    if (result >= 0) result = write_all(frame->data[1], chroma_size);
                } else {
                    int required=av_image_get_buffer_size(AV_PIX_FMT_NV12,width,height,1);
                    if(required!=pixels_size){av_freep(&pixels);pixels=av_malloc(required);pixels_size=required;}
                    if(!pixels){result=AVERROR(ENOMEM);goto finish;}
                    scale=sws_getCachedContext(scale,frame->width,frame->height,frame->format,width,height,AV_PIX_FMT_NV12,SWS_BILINEAR,NULL,NULL,NULL);
                    if(!scale){result=AVERROR(ENOMEM);goto finish;}
                    const AVPixFmtDescriptor *description=av_pix_fmt_desc_get(frame->format);
                    int rgb=description && (description->flags & AV_PIX_FMT_FLAG_RGB);
                    const int *coefficients=sws_getCoefficients(coefficient_id);
                    result=sws_setColorspaceDetails(scale,coefficients,rgb||full,coefficients,full,0,1<<16,1<<16);
                    if(result<0)goto finish;
                    uint8_t *planes[4]={0};int strides[4]={0};av_image_fill_arrays(planes,strides,pixels,AV_PIX_FMT_NV12,width,height,1);
                    result=sws_scale(scale,(const uint8_t *const *)frame->data,frame->linesize,0,frame->height,planes,strides);
                    if(result<0)goto finish;
                    result=record(VIDEO,flags,pts,duration,width,height,0,0,aspect,matrix,pixels,pixels_size);
                }
            } else {
                /* One fixed interleaved format keeps the IPC and native audio queues bounded. */
                if(!resample||audio_rate!=frame->sample_rate||audio_format!=frame->format||av_channel_layout_compare(&audio_layout,&frame->ch_layout)) {
                    swr_free(&resample);av_channel_layout_uninit(&audio_layout);
                    av_channel_layout_copy(&audio_layout,&frame->ch_layout);audio_rate=frame->sample_rate;audio_format=frame->format;
                    AVChannelLayout stereo=AV_CHANNEL_LAYOUT_STEREO;
                    result=swr_alloc_set_opts2(&resample,&stereo,AV_SAMPLE_FMT_FLT,48000,&frame->ch_layout,frame->format,frame->sample_rate,0,NULL);
                    if(result<0||(result=swr_init(resample))<0)goto finish;
                }
                int64_t delay=swr_get_delay(resample,frame->sample_rate);
                int capacity=(int)av_rescale_rnd(delay+frame->nb_samples,48000,frame->sample_rate,AV_ROUND_UP);
                uint8_t *samples=NULL;int line_size=0;
                if((result=av_samples_alloc(&samples,&line_size,2,capacity,AV_SAMPLE_FMT_FLT,0))<0)goto finish;
                int count=swr_convert(resample,&samples,capacity,(const uint8_t **)frame->extended_data,frame->nb_samples);
                int64_t duration=av_rescale_q(frame->nb_samples,(AVRational){1,frame->sample_rate},AV_TIME_BASE_Q);
                int64_t pts=timestamp(decoder,frame,duration)-av_rescale_q(delay,(AVRational){1,frame->sample_rate},AV_TIME_BASE_Q);
                result=count<0?count:record(AUDIO,0,pts,av_rescale_q(count,(AVRational){1,48000},AV_TIME_BASE_Q),0,0,2,48000,(AVRational){0,1},0,samples,(size_t)count*8);
                av_freep(&samples);
            }
            av_frame_unref(frame);if(result<0)goto finish;
        }
        if(result!=AVERROR(EAGAIN)&&result!=AVERROR_EOF)goto finish;
    }
finish:
    close_surface_transport(&transport);
    if(result<0&&!stopping&&result!=AVERROR_EOF){char message[AV_ERROR_MAX_STRING_SIZE];av_strerror(result,message,sizeof(message));fprintf(stderr,"Local playback decoder: %s\n",message);}
    av_freep(&pixels);sws_freeContext(scale);swr_free(&resample);av_channel_layout_uninit(&audio_layout);av_frame_free(&frame);av_frame_free(&host);av_packet_free(&packet);
    avcodec_free_context(&video.codec);avcodec_free_context(&audio.codec);avformat_close_input(&input);avformat_network_deinit();
    if (!stopping && waiting_for_relay) return EX_TEMPFAIL;
    return stopping||result==AVERROR_EOF?0:result<0?1:0;
}
