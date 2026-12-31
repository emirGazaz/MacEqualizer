#import "Audio.h"
#import <CoreAudio/CoreAudio.h>
#import <CoreAudio/AudioHardwareTapping.h>
#import <CoreAudio/CATapDescription.h>
#import "Filter.h"

static OSStatus readProperty(AudioObjectID id, UInt32 key, UInt32 scope, void *value, UInt32 size) {
    AudioObjectPropertyAddress address = {key, scope, 0};
    return AudioObjectGetPropertyData(id, &address, 0, NULL, &size, value);
}
#define READ(obj,key,var) readProperty(obj,key,kAudioObjectPropertyScopeGlobal,&var,sizeof(var))

static NSString *stringProperty(AudioObjectID obj, UInt32 key) {
    CFStringRef value = NULL;
    if (READ(obj, key, value)) return nil;
    return CFBridgingRelease(value);
}

static AudioDeviceID currentOutput(void) {
    AudioDeviceID output = 0;
    READ(kAudioObjectSystemObject, kAudioHardwarePropertyDefaultOutputDevice, output);
    return output;
}

typedef struct {
    Filter filter;
    _Atomic bool invalid;
} Playback;

static OSStatus render(AudioDeviceID dev, const AudioTimeStamp *now,
                       const AudioBufferList *in, const AudioTimeStamp *inputTime,
                       AudioBufferList *out, const AudioTimeStamp *outputTime, void *context) {
    Playback *playback = context;
    Filter *f = &playback->filter;
    if (!in->mNumberBuffers || !out->mNumberBuffers) {
        playback->invalid = true;
        return noErr;
    }
    // The tap follows any hardware inputs on the aggregate device.
    const AudioBuffer *src = &in->mBuffers[in->mNumberBuffers - 1];
    AudioBuffer *dst = &out->mBuffers[0];
    if (!src->mData || !dst->mData || src->mNumberChannels != 2 || dst->mNumberChannels != 2 ||
        src->mDataByteSize != dst->mDataByteSize) {
        playback->invalid = true;
        return noErr;
    }
    unsigned frames = MIN(src->mDataByteSize, dst->mDataByteSize) / (2 * sizeof(float));
    update(f, frames);
    const float *input = src->mData;
    float *output = dst->mData;
    for (unsigned i = 0; i < frames * 2; ++i)
        output[i] = sample(f, i & 1, input[i]);
    return noErr;
}

static BOOL stereo(AudioStreamBasicDescription format) {
    return format.mFormatID == kAudioFormatLinearPCM &&
        (format.mFormatFlags & kAudioFormatFlagIsFloat) &&
        format.mChannelsPerFrame == 2 && format.mBytesPerFrame == 8 &&
        format.mBitsPerChannel == 32 && format.mSampleRate >= 32000;
}

static const AudioObjectPropertyAddress routes[] = {
    {kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal, 0},
    {kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, 0}
};

@implementation Audio {
    AudioObjectPropertyListenerBlock _listener;
    AudioDeviceID _output, _aggregate;
    AudioObjectID _tap;
    AudioDeviceIOProcID _proc;
    Playback _playback;
}
- (BOOL)observeOutputs:(void (^)(void))handler {
    _listener = ^(UInt32 count, const AudioObjectPropertyAddress *changes) { handler(); };
    for (unsigned i = 0; i < sizeof(routes) / sizeof(*routes); i++) {
        if (AudioObjectAddPropertyListenerBlock(kAudioObjectSystemObject, &routes[i],
                                                dispatch_get_main_queue(), _listener)) return NO;
    }
    return YES;
}

- (NSString *)outputUID {
    return stringProperty(currentOutput(), kAudioDevicePropertyDeviceUID) ?: @"";
}

- (NSDictionary<NSString *, NSString *> *)outputs {
    AudioObjectPropertyAddress devices = {kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal, 0};
    AudioObjectPropertyAddress streams = {kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput, 0};
    UInt32 size = 0;
    if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &devices, 0, NULL, &size)) return @{};
    NSMutableData *storage = [NSMutableData dataWithLength:size];
    AudioDeviceID *ids = storage.mutableBytes;
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &devices, 0, NULL, &size, ids)) return @{};
    NSMutableDictionary *names = [NSMutableDictionary dictionary];
    for (unsigned i = 0; i < size / sizeof(AudioDeviceID); ++i) {
        AudioDeviceID device = ids[i];
        UInt32 bytes = 0, hidden = 0;
        if (device == _aggregate || AudioObjectGetPropertyDataSize(device, &streams, 0, NULL, &bytes) || !bytes)
            continue;
        if (!READ(device, kAudioDevicePropertyIsHidden, hidden) && hidden && device != currentOutput())
            continue;
        NSString *uid = stringProperty(device, kAudioDevicePropertyDeviceUID);
        NSString *name = stringProperty(device, kAudioObjectPropertyName);
        if (uid.length && name.length) names[uid] = name;
    }
    return names;
}

- (void)setBand:(int)index gain:(int)db {
    if (index >= 0 && index <= bands)
        atomic_store(&_playback.filter.target[index], MAX(-24, MIN(24, db)));
}

- (BOOL)routeValid {
    double rate = 0;
    return _aggregate && !_playback.invalid && _output == currentOutput() &&
        !READ(_output, kAudioDevicePropertyNominalSampleRate, rate) && rate == _playback.filter.rate;
}

- (NSString *)start {
    [self stop];
    _errorCode = 0;
    NSString *error = [self connect];
    if (error) [self stop];
    return error;
}

- (NSString *)connect {
    _output = currentOutput();
    NSString *uid = stringProperty(_output, kAudioDevicePropertyDeviceUID);
    if (!uid) return @"Ses çıkışı bulunamadı.";
    pid_t pid = getpid();
    AudioObjectID own = 0;
    UInt32 size = sizeof(own);
    AudioObjectPropertyAddress address = { kAudioHardwarePropertyTranslatePIDToProcessObject,
                                           kAudioObjectPropertyScopeGlobal, 0 };
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &address, sizeof(pid), &pid, &size, &own) || !own)
        return @"Uygulamanın ses süreci bulunamadı.";

    CATapDescription *tap = [[CATapDescription alloc] initExcludingProcesses:@[@(own)]
                                                        andDeviceUID:uid withStream:0];
    tap.name = @"MacEqualizer";
    tap.privateTap = YES;
    tap.muteBehavior = CATapMutedWhenTapped;
    OSStatus status = AudioHardwareCreateProcessTap(tap, &_tap);
    if (status) { _errorCode = status; return @"Sistem sesi iznini kontrol et."; }
    AudioStreamBasicDescription format = {0};
    if (READ(_tap, kAudioTapPropertyFormat, format) || !stereo(format))
        return @"Bu çıkış desteklenmiyor. Stereo bir aygıt seç.";
    _playback.invalid = false;
    prepare(&_playback.filter, format.mSampleRate);

    NSDictionary *config = @{
        @kAudioAggregateDeviceNameKey: @"MacEqualizer",
        @kAudioAggregateDeviceUIDKey: NSUUID.UUID.UUIDString,
        @kAudioAggregateDeviceIsPrivateKey: @YES,
        @kAudioAggregateDeviceMainSubDeviceKey: uid,
        @kAudioAggregateDeviceSubDeviceListKey: @[@{@kAudioSubDeviceUIDKey: uid}],
        @kAudioAggregateDeviceTapAutoStartKey: @YES,
        @kAudioAggregateDeviceTapListKey: @[@{@kAudioSubTapUIDKey: tap.UUID.UUIDString,
                                              @kAudioSubTapDriftCompensationKey: @YES}]
    };
    status = AudioHardwareCreateAggregateDevice((__bridge CFDictionaryRef)config, &_aggregate);
    if (status) { _errorCode = status; return @"Ses çıkışı hazırlanamadı."; }
    AudioStreamBasicDescription output = {0};
    if (readProperty(_aggregate, kAudioDevicePropertyStreamFormat, kAudioObjectPropertyScopeOutput,
                     &output, sizeof(output)) || !stereo(output) || output.mSampleRate != format.mSampleRate)
        return @"Çıkış biçimi uyumsuz. 44,1 veya 48 kHz stereo dene.";
    status = AudioDeviceCreateIOProcID(_aggregate, render, &_playback, &_proc);
    if (!status) status = [self selectTapInput];
    if (!status) status = AudioDeviceStart(_aggregate, _proc);
    if (status) { _errorCode = status; return @"Ses başlatılamadı. Sistem sesi iznini kontrol et."; }
    return nil;
}

// Do not read hardware inputs if the selected output also has a microphone.
- (OSStatus)selectTapInput {
    AudioObjectPropertyAddress address = {kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput, 0};
    UInt32 size = 0;
    OSStatus status = AudioObjectGetPropertyDataSize(_aggregate, &address, 0, NULL, &size);
    if (status) return status;
    UInt32 count = size / sizeof(AudioStreamID);
    if (!count) return kAudioHardwareBadStreamError;
    if (count == 1) return noErr;
    size = sizeof(AudioHardwareIOProcStreamUsage) + (count - 1) * sizeof(UInt32);
    AudioHardwareIOProcStreamUsage *usage = calloc(1, size);
    if (!usage) return kAudioHardwareUnspecifiedError;
    usage->mIOProc = _proc;
    usage->mNumberStreams = count;
    usage->mStreamIsOn[count - 1] = 1;
    address.mSelector = kAudioDevicePropertyIOProcStreamUsage;
    status = AudioObjectSetPropertyData(_aggregate, &address, 0, NULL, size, usage);
    free(usage);
    return status;
}

- (void)stop {
    if (_proc) {
        AudioDeviceStop(_aggregate, _proc);
        AudioDeviceDestroyIOProcID(_aggregate, _proc);
        _proc = NULL;
    }
    if (_aggregate) AudioHardwareDestroyAggregateDevice(_aggregate);
    if (_tap) AudioHardwareDestroyProcessTap(_tap);
    _aggregate = _tap = 0;
}
- (void)dealloc {
    if (_listener) {
        for (unsigned i = 0; i < sizeof(routes) / sizeof(*routes); i++)
            AudioObjectRemovePropertyListenerBlock(kAudioObjectSystemObject, &routes[i],
                                                    dispatch_get_main_queue(), _listener);
    }
    [self stop];
}
@end
