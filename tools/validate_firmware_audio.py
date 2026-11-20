"""Host tests for I2S configuration, PCM conversion, short transfers and init cleanup.

Run with --compiler path/to/zig.exe. This does not emulate physical I2S hardware.
"""

import argparse
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compiler", type=Path, required=True)
    args = parser.parse_args()
    work = ROOT / ".venv/firmware-audio-test"
    work.mkdir(parents=True, exist_ok=True)
    tempfile.tempdir = str(work)
    for key in ("TEMP", "TMP", "TMPDIR"):
        os.environ[key] = str(work)
    os.environ["ZIG_GLOBAL_CACHE_DIR"] = str(
        ROOT / ".venv/firmware-validation-work/audio-zig-cache"
    )
    os.environ["ZIG_LOCAL_CACHE_DIR"] = str(work / "zig-local")
    (work / "driver").mkdir(exist_ok=True)
    (work / "sdkconfig.h").write_text("#pragma once\n")
    (work / "esp_attr.h").write_text("#pragma once\n#define IRAM_ATTR\n")
    (work / "esp_log.h").write_text(
        "#pragma once\n#define ESP_LOGE(...) ((void)0)\n#define ESP_LOGI(...) ((void)0)\n"
    )
    (work / "driver/i2s_std.h").write_text(r"""
#pragma once
#include <cstdint>
#include <cstddef>
using esp_err_t=int; using i2s_chan_handle_t=void*;
constexpr int ESP_OK=0, I2S_NUM_0=0, I2S_ROLE_MASTER=0;
constexpr int I2S_GPIO_UNUSED=-1, GPIO_NUM_11=11, GPIO_NUM_12=12, GPIO_NUM_13=13, GPIO_NUM_14=14;
constexpr int I2S_DATA_BIT_WIDTH_32BIT=32, I2S_SLOT_MODE_MONO=1;
constexpr int I2S_MCLK_MULTIPLE_256=256, I2S_MCLK_MULTIPLE_384=384, I2S_MCLK_MULTIPLE_512=512;
constexpr int I2S_STD_SLOT_LEFT=1, I2S_STD_SLOT_RIGHT=2, I2S_STD_SLOT_BOTH=3;
struct i2s_chan_config_t {bool auto_clear_after_cb; int dma_desc_num; int dma_frame_num;};
struct i2s_event_data_t {};
using callback=bool (*)(i2s_chan_handle_t,i2s_event_data_t*,void*);
struct i2s_event_callbacks_t {callback on_recv_q_ovf;};
struct clock_config {int rate; int mclk_multiple;};
struct slot_config {int width; int mode; int slot_mask;};
struct gpio_config {int mclk,bclk,ws,dout,din; struct {bool mclk_inv,bclk_inv,ws_inv;} invert_flags;};
struct i2s_std_config_t {clock_config clk_cfg; slot_config slot_cfg; gpio_config gpio_cfg;};
#define I2S_CHANNEL_DEFAULT_CONFIG(...) {false,6,240}
#define I2S_STD_CLK_DEFAULT_CONFIG(rate) {rate, I2S_MCLK_MULTIPLE_256}
#define I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(width,mode) {width,mode,1}
const char *esp_err_to_name(esp_err_t);
esp_err_t i2s_new_channel(const i2s_chan_config_t*,i2s_chan_handle_t*,i2s_chan_handle_t*);
esp_err_t i2s_channel_init_std_mode(i2s_chan_handle_t,const i2s_std_config_t*);
esp_err_t i2s_channel_register_event_callback(i2s_chan_handle_t,const i2s_event_callbacks_t*,void*);
esp_err_t i2s_channel_enable(i2s_chan_handle_t);
esp_err_t i2s_channel_disable(i2s_chan_handle_t);
esp_err_t i2s_del_channel(i2s_chan_handle_t);
esp_err_t i2s_channel_read(i2s_chan_handle_t,void*,size_t,size_t*,uint32_t);
esp_err_t i2s_channel_write(i2s_chan_handle_t,const void*,size_t,size_t*,uint32_t);
""")
    (work / "test.cpp").write_text(r"""
#include "audio.h"
#include "driver/i2s_std.h"
#include <cassert>
#include <vector>
#include <cstdio>
#include <cstdlib>
#undef assert
#define assert(condition) do { if(!(condition)) { std::fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#condition);std::exit(1); } } while(false)
int tx_token,rx_token;
bool fail_init=true, short_io=false, fail_io=false;
int deleted=0, disabled=0, init_calls=0;
callback overflow=nullptr;
std::vector<int32_t> sent;
const char *esp_err_to_name(esp_err_t){return "mock";}
esp_err_t i2s_new_channel(const i2s_chan_config_t *c,void **tx,void **rx){
    assert(c->auto_clear_after_cb && c->dma_desc_num==8);
    *tx=&tx_token; *rx=&rx_token; return 0;
}
esp_err_t i2s_channel_init_std_mode(void *h,const i2s_std_config_t *c){
    ++init_calls;
    assert(c->clk_cfg.rate==16000 && c->slot_cfg.width==32 && c->slot_cfg.mode==1);
    assert(c->gpio_cfg.bclk==13 && c->gpio_cfg.ws==12);
    assert(c->slot_cfg.slot_mask==(h==&rx_token ? I2S_STD_SLOT_LEFT : I2S_STD_SLOT_BOTH));
    return fail_init ? -1 : 0;
}
esp_err_t i2s_channel_register_event_callback(void*,const i2s_event_callbacks_t *c,void*){overflow=c->on_recv_q_ovf;return 0;}
esp_err_t i2s_channel_enable(void*){return 0;}
esp_err_t i2s_channel_disable(void*){++disabled;return 0;}
esp_err_t i2s_del_channel(void*){++deleted;return 0;}
esp_err_t i2s_channel_read(void*,void *p,size_t n,size_t *done,uint32_t timeout){
    assert(timeout==1000 && n<=512*4);
    auto *out=static_cast<int32_t*>(p);
    for(size_t i=0;i<n/4;++i) out[i]=(i%2 ? -32768 : 32767)*65536;
    *done=short_io ? n-4 : n; return fail_io ? -1 : 0;
}
esp_err_t i2s_channel_write(void*,const void *p,size_t n,size_t *done,uint32_t timeout){
    assert(timeout==1000 && n<=512*4);
    const auto *in=static_cast<const int32_t*>(p);sent.insert(sent.end(),in,in+n/4);
    *done=short_io ? n-4 : n;return fail_io ? -1 : 0;
}
int main(){
    int16_t out[1025]={};
    assert(!audio_read(out,1) && !audio_write(out,1));
    assert(!audio_init() && deleted==2 && disabled==0);
    fail_init=false;assert(audio_init());
    const int calls=init_calls;assert(audio_init() && calls==init_calls);
    assert(audio_read(out,1025));
    for(int i=0;i<1025;++i) assert(out[i]==(i%2 ? -32768 : 32767));
    assert(audio_write(out,1025) && sent.size()==1025);
    for(int i=0;i<1025;++i) assert(sent[i]==static_cast<int32_t>(out[i])*65536);
    assert(!audio_read(nullptr,1) && !audio_write(nullptr,1));
    assert(!audio_read(out,0) && !audio_write(out,0));
    short_io=true;assert(!audio_read(out,20) && !audio_write(out,20));short_io=false;
    fail_io=true;assert(!audio_read(out,20) && !audio_write(out,20));
    assert(audio_rx_overruns()==0);overflow(nullptr,nullptr,nullptr);assert(audio_rx_overruns()==1);
    std::puts("PASS: I2S slot/clock contract, idle silence, init cleanup/retry, bounded transfers, signed PCM, short/error I/O, overflow counter.");
}
""")
    binary = work / "audio_test.exe"
    subprocess.run(
        [
            str(args.compiler.resolve()),
            "c++",
            "-std=c++17",
            "-O2",
            str(work / "test.cpp"),
            str(ROOT / "SmartCry-ESP32/main/audio.cpp"),
            "-I",
            str(work),
            "-I",
            str(ROOT / "SmartCry-ESP32/main"),
            "-o",
            str(binary),
        ],
        check=True,
        timeout=240,
    )
    subprocess.run([str(binary)], check=True, timeout=15)


if __name__ == "__main__":
    main()
