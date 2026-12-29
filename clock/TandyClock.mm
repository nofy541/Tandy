#import "TandyClock.h"
#import "ClockCore.h"
#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <rootless.h>
#import <notify.h>

static char TCOverlayKey;
static NSString *const TCAnimationKey = @"app.tandy.clock.frames";
static NSString *const TCPreferences = @"app.tandy.clock";
static NSHashTable<UIView *> *TCHosts;

@interface TCGlyph : NSObject
@property (nonatomic, copy) NSArray *frames;
@property (nonatomic, copy) NSArray<NSNumber *> *times;
@property (nonatomic) double duration;
@property (nonatomic) double aspect;
@end
@implementation TCGlyph
@end

@interface TandyClock ()
@property (nonatomic, weak) UIView *nativeTime;
@property (nonatomic, strong) NSArray<TCGlyph *> *glyphs;
@property (nonatomic, strong) NSArray<UIImageView *> *slots;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, strong) NSCalendar *calendar;
@property (nonatomic, copy) NSString *lastTime;
@property (nonatomic) BOOL seconds;
@property (nonatomic) BOOL animated;
@property (nonatomic) BOOL ownsOpacity;
@property (nonatomic) float savedOpacity;
@property (nonatomic) double epoch;
@property (nonatomic) double digitAspect;
@property (nonatomic) double desiredHeight;
@property (nonatomic) double offset;
- (void)tick:(CADisplayLink *)link;
@end

@interface TCTickProxy : NSObject
@property (nonatomic, weak) TandyClock *owner;
- (void)fire:(CADisplayLink *)link;
@end
@implementation TCTickProxy
- (void)fire:(CADisplayLink *)link { [self.owner tick:link]; }
@end

@implementation TandyClock

+ (void)prepareConnection {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        TCHosts = [NSHashTable weakObjectsHashTable];
        static int pingToken, reloadToken;
        notify_register_dispatch("app.tandy.clock.ping", &pingToken, dispatch_get_main_queue(), ^(int token) {
            (void)token; notify_post("app.tandy.clock.pong");
        });
        notify_register_dispatch("app.tandy.clock.reload", &reloadToken, dispatch_get_main_queue(), ^(int token) {
            (void)token;
            CFPreferencesAppSynchronize((__bridge CFStringRef)TCPreferences);
            for (UIView *host in TCHosts.allObjects) {
                [TandyClock detachFromHost:host]; [host setNeedsLayout];
            }
        });
    });
}

+ (id)preference:(NSString *)key fallback:(id)fallback {
    id value = CFBridgingRelease(CFPreferencesCopyAppValue((__bridge CFStringRef)key, (__bridge CFStringRef)TCPreferences));
    return value ?: fallback;
}

+ (TCGlyph *)loadGlyph:(NSString *)name folder:(NSString *)folder budget:(NSUInteger *)budget {
    NSURL *url = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"gif"]]];
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!source) return nil;
    size_t count = CGImageSourceGetCount(source);
    if (!count || count > 180) { CFRelease(source); return nil; }
    NSMutableArray *frames = [NSMutableArray array], *delays = [NSMutableArray array];
    double duration = 0, aspect = 0;
    for (size_t i = 0; i < count; i++) {
        NSDictionary *properties = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(source, i, NULL));
        NSUInteger width = [properties[(__bridge NSString *)kCGImagePropertyPixelWidth] unsignedIntegerValue];
        NSUInteger height = [properties[(__bridge NSString *)kCGImagePropertyPixelHeight] unsignedIntegerValue];
        /* Bound decoded memory BEFORE asking ImageIO to allocate a frame. */
        if (!width || !height || width > 1024 || height > 1024 || width * height * 4 > 48 * 1024 * 1024 - *budget) {
            CFRelease(source); return nil;
        }
        CGImageRef frame = CGImageSourceCreateImageAtIndex(source, i, NULL);
        if (!frame) { CFRelease(source); return nil; }
        *budget += CGImageGetBytesPerRow(frame) * CGImageGetHeight(frame);
        if (*budget > 48 * 1024 * 1024) { CGImageRelease(frame); CFRelease(source); return nil; }
        aspect = (double)CGImageGetWidth(frame) / CGImageGetHeight(frame);
        [frames addObject:(__bridge id)frame]; CGImageRelease(frame);
        NSDictionary *gif = properties[(__bridge NSString *)kCGImagePropertyGIFDictionary];
        NSNumber *delay = gif[(__bridge NSString *)kCGImagePropertyGIFUnclampedDelayTime] ?: gif[(__bridge NSString *)kCGImagePropertyGIFDelayTime];
        double d = TCFrameDelay(delay.doubleValue);
        [delays addObject:@(d)]; duration += d;
    }
    CFRelease(source);
    NSMutableArray *times = [NSMutableArray array]; double cursor = 0;
    for (NSNumber *delay in delays) { [times addObject:@(cursor / duration)]; cursor += delay.doubleValue; }
    /* A final repeated frame provides the t=1 endpoint for discrete timing. */
    [frames addObject:frames.lastObject]; [times addObject:@1];
    TCGlyph *glyph = [TCGlyph new]; glyph.frames = frames; glyph.times = times;
    glyph.duration = duration; glyph.aspect = aspect; return glyph;
}

+ (NSArray<TCGlyph *> *)glyphPack {
    /* All clock hosts share decoded images. Lock-screen editing can create
       several hosts; it must not decode another full pack for each one. */
    static NSArray<TCGlyph *> *pack;
    static CFAbsoluteTime retryAfter = 0;
    if (pack) return pack;
    if (CFAbsoluteTimeGetCurrent() < retryAfter) return nil;
    NSString *folder = ROOT_PATH_NS(@"/Library/Application Support/TandyClock/Anime");
    NSMutableArray *glyphs = [NSMutableArray array]; NSUInteger budget = 0;
    for (unsigned i = 0; i < 11; i++) {
        NSString *name = i < 10 ? [NSString stringWithFormat:@"%u", i] : @"colon";
        TCGlyph *glyph = [self loadGlyph:name folder:folder budget:&budget];
        if (!glyph) { retryAfter = CFAbsoluteTimeGetCurrent() + 10; return nil; }
        [glyphs addObject:glyph];
    }
    pack = [glyphs copy]; return pack;
}

- (instancetype)initWithTimeView:(UIView *)timeView {
    self = [super initWithFrame:CGRectZero]; if (!self) return nil;
    self.nativeTime = timeView;
    self.seconds = [[[self class] preference:@"seconds" fallback:@YES] boolValue];
    self.animated = [[[self class] preference:@"animated" fallback:@YES] boolValue];
    self.desiredHeight = [[[self class] preference:@"height" fallback:@92] doubleValue];
    self.offset = [[[self class] preference:@"offset" fallback:@0] doubleValue];
    if (!isfinite(self.desiredHeight)) self.desiredHeight = 92;
    if (!isfinite(self.offset)) self.offset = 0;
    self.desiredHeight = fmin(180, fmax(40, self.desiredHeight)); self.offset = fmin(100, fmax(-100, self.offset));
    self.glyphs = [[self class] glyphPack]; if (!self.glyphs) return nil;
    for (unsigned i = 0; i < 10; i++) self.digitAspect = fmax(self.digitAspect, self.glyphs[i].aspect);
    NSMutableArray *slots = [NSMutableArray array];
    for (unsigned i = 0; i < (self.seconds ? 8u : 5u); i++) {
        UIImageView *view = [UIImageView new]; view.contentMode = UIViewContentModeScaleAspectFit;
        view.isAccessibilityElement = NO; [self addSubview:view]; [slots addObject:view];
    }
    self.slots = slots; self.calendar = [NSCalendar autoupdatingCurrentCalendar]; self.epoch = CACurrentMediaTime();
    self.userInteractionEnabled = NO; self.isAccessibilityElement = NO;
    return self;
}

+ (void)layoutInHost:(UIView *)host timeView:(UIView *)timeView {
    if (!NSThread.isMainThread || !host.window || !timeView || timeView.superview == nil) return;
    [self prepareConnection]; [TCHosts addObject:host];
    if (![[self preference:@"enabled" fallback:@YES] boolValue]) { [self detachFromHost:host]; return; }
    TandyClock *clock = objc_getAssociatedObject(host, &TCOverlayKey);
    if (clock && clock.nativeTime != timeView) { [self detachFromHost:host]; clock = nil; }
    if (!clock) {
        /* Validate the ENTIRE pack before suppressing the stock clock. */
        clock = [[self alloc] initWithTimeView:timeView]; if (!clock) return;
        objc_setAssociatedObject(host, &TCOverlayKey, clock, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [host addSubview:clock];
    }
    CGRect nativeRect = [host convertRect:timeView.bounds fromView:timeView];
    if (CGRectIsEmpty(nativeRect) || !isfinite(nativeRect.size.width) || !isfinite(nativeRect.size.height)) {
        [self detachFromHost:host]; return;
    }
    CGFloat available = MIN(CGRectGetWidth(host.bounds) - 16, CGRectGetWidth(nativeRect));
    TCLayout layout = TCMakeLayout(clock.desiredHeight, available, clock.digitAspect, clock.glyphs[10].aspect, clock.seconds);
    if (!layout.count) { [self detachFromHost:host]; return; }
    clock.frame = CGRectMake(CGRectGetMidX(nativeRect) - layout.width / 2,
                             CGRectGetMidY(nativeRect) - layout.height / 2 + clock.offset, layout.width, layout.height);
    CGFloat x = 0;
    for (unsigned i = 0; i < layout.count; i++) {
        CGFloat width = (i == 2 || i == 5) ? layout.colonWidth : layout.digitWidth;
        clock.slots[i].frame = CGRectMake(x, 0, width, layout.height); x += width + layout.gap;
    }
    [clock tick:nil];
    if (!clock.ownsOpacity) { clock.savedOpacity = timeView.layer.opacity; clock.ownsOpacity = YES; }
    /* Hide rendering only; preserve the real clock's accessibility and layout. */
    CABasicAnimation *hide = [CABasicAnimation animationWithKeyPath:@"opacity"];
    hide.fromValue = @0; hide.toValue = @0; hide.duration = 1; hide.speed = 0; hide.timeOffset = 0.5;
    hide.removedOnCompletion = NO; hide.fillMode = kCAFillModeBoth;
    [timeView.layer addAnimation:hide forKey:@"app.tandy.clock.hide"];
    [clock start];
}

+ (void)detachFromHost:(UIView *)host {
    TandyClock *clock = objc_getAssociatedObject(host, &TCOverlayKey); if (!clock) return;
    [clock.displayLink invalidate]; clock.displayLink = nil;
    if (clock.ownsOpacity) {
        [clock.nativeTime.layer removeAnimationForKey:@"app.tandy.clock.hide"];
        clock.nativeTime.layer.opacity = clock.savedOpacity; clock.ownsOpacity = NO;
    }
    [clock removeFromSuperview]; objc_setAssociatedObject(host, &TCOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)start {
    if (self.displayLink) return;
    TCTickProxy *proxy = [TCTickProxy new]; proxy.owner = self;
    self.displayLink = [CADisplayLink displayLinkWithTarget:proxy selector:@selector(fire:)];
    self.displayLink.preferredFrameRateRange = CAFrameRateRangeMake(1, 4, 4);
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)tick:(CADisplayLink *)link {
    (void)link;
    BOOL animate = self.animated && !NSProcessInfo.processInfo.lowPowerModeEnabled && !UIAccessibilityIsReduceMotionEnabled();
    NSDateComponents *c = [self.calendar components:NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond fromDate:NSDate.date];
    unsigned char digits[6]; if (!TCWallDigits((int)c.hour, (int)c.minute, (int)c.second, digits)) return;
    NSString *stamp = [NSString stringWithFormat:@"%02ld%02ld%02ld/%d", (long)c.hour, (long)c.minute, (long)c.second, animate];
    if ([stamp isEqualToString:self.lastTime]) return; self.lastTime = stamp;
    unsigned digit = 0;
    for (unsigned i = 0; i < self.slots.count; i++) {
        TCGlyph *glyph = self.glyphs[(i == 2 || i == 5) ? 10 : digits[digit++]];
        UIImageView *slot = self.slots[i];
        /* Do not restart unchanged glyphs at a second rollover. */
        NSString *identity = [NSString stringWithFormat:@"%p/%d", glyph, animate];
        if ([slot.accessibilityIdentifier isEqualToString:identity]) continue;
        slot.accessibilityIdentifier = identity;
        [slot.layer removeAnimationForKey:TCAnimationKey];
        slot.image = [UIImage imageWithCGImage:(__bridge CGImageRef)glyph.frames.firstObject];
        if (animate && glyph.frames.count > 2) {
            CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:@"contents"];
            animation.values = glyph.frames; animation.keyTimes = glyph.times; animation.calculationMode = kCAAnimationDiscrete;
            animation.duration = glyph.duration; animation.repeatCount = HUGE_VALF;
            animation.beginTime = [slot.layer convertTime:self.epoch fromLayer:nil];
            [slot.layer addAnimation:animation forKey:TCAnimationKey];
        }
    }
}
- (void)dealloc {
    [_displayLink invalidate];
    if (_ownsOpacity) {
        [_nativeTime.layer removeAnimationForKey:@"app.tandy.clock.hide"];
        _nativeTime.layer.opacity = _savedOpacity;
    }
}
@end
