// BearReborn - Tumblr 34.4 (iOS 15+)
// Hook points below were verified against the decrypted Tumblr 34.4 binary
// (ObjC runtime metadata + Core Data model), not guessed.

#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>
#import <Photos/Photos.h>
#import <objc/runtime.h>
#import <objc/message.h>

// ---------------------------------------------------------------------------
// Forward declarations (Swift classes exposed to ObjC via @objc, found in the
// binary's ObjC metadata). Needed so `self` can be messaged inside hooks.
// ---------------------------------------------------------------------------
@interface TMTimelineObjectFeedVisibilityDeterminer : NSObject
+ (NSArray *)visibleTimelineObjectsWithTimelineObjects:(NSArray *)objects context:(id)context;
+ (BOOL)isVisibleForTimelineObject:(id)object context:(id)context;
@end

@interface _TtC6Tumblr17PostCellResponder : NSObject
- (void)likePost:(id)post carouselIndex:(id)index;
@end

@interface _TtC6Tumblr20PostControlResponder : NSObject
- (void)likeWithPost:(id)post postControl:(id)control;
@end

@interface _TtC13TMVideoPlayer17VideoPlaybackView : UIView
- (void)longPressedWithGesture:(UILongPressGestureRecognizer *)gesture;
@end

@interface _TtC13TMVideoPlayer11VideoPlayer : NSObject
- (void)playerDidPlayToEnd:(NSNotification *)note;
@end

static char kLastScrollOffsetKey;

#pragma mark - Helpers

static UIViewController *TopViewController(void) {
    UIWindow *keyWindow = nil;
    UIWindow *fallback = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (!fallback) fallback = w;
            if (w.isKeyWindow) { keyWindow = w; break; }
        }
        if (keyWindow) break;
    }
    UIViewController *vc = (keyWindow ?: fallback).rootViewController;
    while (vc.presentedViewController) {
        vc = vc.presentedViewController;
    }
    return vc;
}

static void ShowBannerAlert(NSString *title, NSString *message) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                       message:message
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [TopViewController() presentViewController:alert animated:YES completion:nil];
    });
}

#pragma mark - Hide ads / sponsored posts
//
// Tumblr's dashboard is a UITableView driven by Swift segments, but the model
// objects pass through TMTimelineObjectFeedVisibilityDeterminer, which decides
// what is shown. Filtering there removes the row entirely (no blank gaps).

static NSArray<Class> *AdObjectClasses(void) {
    static NSArray<Class> *classes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray<NSString *> *names = @[
            @"TMNimbusAd", @"TMBackfillAd", @"ClientSideAd", @"ClientSideAdWaterfall",
            @"BiddableSDKAd", @"_TtC10CoreTumblr14DisplayIOS2SAd"
        ];
        NSMutableArray *found = [NSMutableArray array];
        for (NSString *n in names) {
            Class c = NSClassFromString(n);
            if (c) [found addObject:c];
        }
        classes = found;
    });
    return classes;
}

static BOOL IsAdOrSponsored(id obj) {
    if (!obj) return NO;
    for (Class c in AdObjectClasses()) {
        if ([obj isKindOfClass:c]) return YES;
    }
    // Promoted (Blaze) posts are normal posts flagged on the TMPost.
    static Class postObjClass;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ postObjClass = NSClassFromString(@"TMPostTimelineObject"); });
    if (postObjClass && [obj isKindOfClass:postObjClass]) {
        @try {
            id post = [obj valueForKey:@"post"];
            if (post && [post respondsToSelector:@selector(isSponsored)]) {
                return ((BOOL (*)(id, SEL))objc_msgSend)(post, @selector(isSponsored));
            }
        } @catch (__unused NSException *e) {}
    }
    return NO;
}

%hook TMTimelineObjectFeedVisibilityDeterminer
+ (BOOL)isVisibleForTimelineObject:(id)object context:(id)context {
    if (IsAdOrSponsored(object)) return NO;
    return %orig;
}

+ (NSArray *)visibleTimelineObjectsWithTimelineObjects:(NSArray *)objects context:(id)context {
    NSArray *result = %orig;
    if (![result isKindOfClass:[NSArray class]]) return result;
    NSMutableArray *filtered = [NSMutableArray arrayWithCapacity:result.count];
    for (id obj in result) {
        if (!IsAdOrSponsored(obj)) [filtered addObject:obj];
    }
    return filtered.count == result.count ? result : filtered;
}
%end

#pragma mark - Confirm likes
//
// Both like entry points in 34.4: the post-control heart button and the
// cell-level responder (double-tap etc.). Only *liking* is confirmed; unliking
// goes straight through. A short bypass window stops the confirmed action from
// re-prompting if one responder calls the other.

static CFTimeInterval gLikeBypassUntil = 0;

static BOOL PostIsAlreadyLiked(id post) {
    @try {
        return [[post valueForKey:@"liked"] boolValue];
    } @catch (__unused NSException *e) {
        return NO;
    }
}

static BOOL ShouldPromptForLike(id post) {
    if (CACurrentMediaTime() < gLikeBypassUntil) return NO;
    if (PostIsAlreadyLiked(post)) return NO;
    return YES;
}

static void PromptLike(void (^proceed)(void)) {
    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"Confirm Like"
                                                                     message:@"Do you want to like this post?"
                                                              preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:@"Like" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        gLikeBypassUntil = CACurrentMediaTime() + 1.5;
        proceed();
    }]];
    [confirm addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [TopViewController() presentViewController:confirm animated:YES completion:nil];
}

%hook _TtC6Tumblr17PostCellResponder
- (void)likePost:(id)post carouselIndex:(id)index {
    if (!ShouldPromptForLike(post)) { %orig; return; }
    _TtC6Tumblr17PostCellResponder *responder = self;
    PromptLike(^{ [responder likePost:post carouselIndex:index]; });
}
%end

%hook _TtC6Tumblr20PostControlResponder
- (void)likeWithPost:(id)post postControl:(id)control {
    if (!ShouldPromptForLike(post)) { %orig; return; }
    _TtC6Tumblr20PostControlResponder *responder = self;
    PromptLike(^{ [responder likeWithPost:post postControl:control]; });
}
%end

#pragma mark - Save video to Photos

@interface VideoDownloadHandler : NSObject
+ (instancetype)shared;
- (void)presentSaveSheetFromView:(UIView *)view;
@end

@implementation VideoDownloadHandler
+ (instancetype)shared {
    static VideoDownloadHandler *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ instance = [[VideoDownloadHandler alloc] init]; });
    return instance;
}

- (AVPlayer *)findPlayerInView:(UIView *)view {
    // DashboardVideoPlaybackView exposes its AVPlayerLayer as `playerLayer`.
    if ([view respondsToSelector:NSSelectorFromString(@"playerLayer")]) {
        id layer = [view valueForKey:@"playerLayer"];
        if ([layer isKindOfClass:[AVPlayerLayer class]] && ((AVPlayerLayer *)layer).player) {
            return ((AVPlayerLayer *)layer).player;
        }
    }
    if ([view.layer isKindOfClass:[AVPlayerLayer class]]) {
        AVPlayer *p = ((AVPlayerLayer *)view.layer).player;
        if (p) return p;
    }
    for (CALayer *sublayer in view.layer.sublayers) {
        if ([sublayer isKindOfClass:[AVPlayerLayer class]]) {
            AVPlayer *p = ((AVPlayerLayer *)sublayer).player;
            if (p) return p;
        }
    }
    for (UIView *subview in view.subviews) {
        AVPlayer *p = [self findPlayerInView:subview];
        if (p) return p;
    }
    return nil;
}

- (void)presentSaveSheetFromView:(UIView *)view {
    AVPlayer *player = [self findPlayerInView:view];
    AVAsset *asset = player.currentItem.asset;

    if (![asset isKindOfClass:[AVURLAsset class]]) {
        ShowBannerAlert(@"Download Failed", @"Could not locate direct video stream URL.");
        return;
    }

    NSURL *videoURL = ((AVURLAsset *)asset).URL;
    if (!videoURL || videoURL.isFileURL) return;

    if ([videoURL.pathExtension.lowercaseString isEqualToString:@"m3u8"]) {
        ShowBannerAlert(@"Not Supported", @"This video is an HLS stream (.m3u8) and can't be saved directly.");
        return;
    }

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"BearReborn"
                                                                   message:@"Save this video to Photos?"
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Save Video to Photos" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self downloadAndSaveVideo:videoURL];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    sheet.popoverPresentationController.sourceView = view;
    sheet.popoverPresentationController.sourceRect = view.bounds;
    [TopViewController() presentViewController:sheet animated:YES completion:nil];
}

- (void)downloadAndSaveVideo:(NSURL *)url {
    NSURLSessionDownloadTask *task = [[NSURLSession sharedSession] downloadTaskWithURL:url completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        NSInteger code = [response isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)response).statusCode : 200;
        if (error || !location || code >= 400) {
            ShowBannerAlert(@"Download Error", error.localizedDescription ?: [NSString stringWithFormat:@"Failed to download video (HTTP %ld).", (long)code]);
            return;
        }

        NSString *ext = url.pathExtension.lowercaseString;
        if (![ext isEqualToString:@"mov"]) ext = @"mp4";
        NSString *tempPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@", [NSUUID UUID].UUIDString, ext]];
        NSURL *tempURL = [NSURL fileURLWithPath:tempPath];
        NSError *moveError = nil;
        if (![[NSFileManager defaultManager] moveItemAtURL:location toURL:tempURL error:&moveError]) {
            ShowBannerAlert(@"Download Error", moveError.localizedDescription ?: @"Could not store the downloaded file.");
            return;
        }

        void (^save)(PHAuthorizationStatus) = ^(PHAuthorizationStatus status) {
            if (status == PHAuthorizationStatusAuthorized || status == PHAuthorizationStatusLimited) {
                [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
                    [PHAssetChangeRequest creationRequestForAssetFromVideoAtFileURL:tempURL];
                } completionHandler:^(BOOL success, NSError *saveError) {
                    [[NSFileManager defaultManager] removeItemAtURL:tempURL error:nil];
                    if (success) {
                        ShowBannerAlert(@"Saved", @"Video saved to your Photos library.");
                    } else {
                        ShowBannerAlert(@"Save Error", saveError.localizedDescription ?: @"Could not save to Photos.");
                    }
                }];
            } else {
                [[NSFileManager defaultManager] removeItemAtURL:tempURL error:nil];
                ShowBannerAlert(@"Permission Denied", @"Enable Photos access for Tumblr in Settings.");
            }
        };

        if (@available(iOS 14, *)) {
            [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:save];
        } else {
            [PHPhotoLibrary requestAuthorization:save];
        }
    }];
    [task resume];
}
@end

// Tumblr's own video view (TMVideoPlayer.VideoPlaybackView) already owns a
// long-press recognizer, so we take over its handler instead of stacking a
// second recognizer on top. Only real videos use this view; GIFs use
// GIFPlayerView and are unaffected.
%hook _TtC13TMVideoPlayer17VideoPlaybackView
- (void)longPressedWithGesture:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [[VideoDownloadHandler shared] presentSaveSheetFromView:(UIView *)self];
    }
    // Original long-press action intentionally replaced.
}
%end

#pragma mark - Disable auto-replay
//
// TMVideoPlayer.VideoPlayer.playerDidPlayToEnd: is the end-of-video handler.
// While it runs, block the rewind-to-start and the follow-up play() so the
// video stays on its last frame. Scoped to this handler only, so GIF loops
// and manual scrubbing are untouched.

static int gInPlayToEnd = 0;

%hook _TtC13TMVideoPlayer11VideoPlayer
- (void)playerDidPlayToEnd:(NSNotification *)note {
    gInPlayToEnd++;
    %orig;
    gInPlayToEnd--;
}
%end

%hook AVPlayer
- (void)play {
    if (gInPlayToEnd > 0) return;
    %orig;
}
- (void)seekToTime:(CMTime)time {
    if (gInPlayToEnd > 0 && CMTimeCompare(time, kCMTimeZero) == 0) return;
    %orig;
}
- (void)seekToTime:(CMTime)time completionHandler:(void (^)(BOOL finished))completionHandler {
    if (gInPlayToEnd > 0 && CMTimeCompare(time, kCMTimeZero) == 0) {
        if (completionHandler) completionHandler(NO);
        return;
    }
    %orig;
}
- (void)seekToTime:(CMTime)time toleranceBefore:(CMTime)before toleranceAfter:(CMTime)after {
    if (gInPlayToEnd > 0 && CMTimeCompare(time, kCMTimeZero) == 0) return;
    %orig;
}
- (void)seekToTime:(CMTime)time toleranceBefore:(CMTime)before toleranceAfter:(CMTime)after completionHandler:(void (^)(BOOL finished))completionHandler {
    if (gInPlayToEnd > 0 && CMTimeCompare(time, kCMTimeZero) == 0) {
        if (completionHandler) completionHandler(NO);
        return;
    }
    %orig;
}
%end

#pragma mark - Undo scroll-to-top
//
// Status-bar tap scrolls to top and remembers where you were; tapping again
// while still at the top jumps back. (UIKit-level, works for any scroll view.)

%hook UIScrollView
- (BOOL)_scrollToTopIfPossible:(BOOL)animated {
    CGFloat topInset = self.adjustedContentInset.top;
    if (self.contentOffset.y > -topInset + 50.0) {
        objc_setAssociatedObject(self, &kLastScrollOffsetKey, [NSValue valueWithCGPoint:self.contentOffset], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return %orig;
    }
    NSValue *saved = objc_getAssociatedObject(self, &kLastScrollOffsetKey);
    if (saved) {
        [self setContentOffset:[saved CGPointValue] animated:animated];
        objc_setAssociatedObject(self, &kLastScrollOffsetKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return YES;
    }
    return %orig;
}
%end
