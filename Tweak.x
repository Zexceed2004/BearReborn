#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>
#import <objc/runtime.h>

static void *kHasDownloadGestureKey = &kHasDownloadGestureKey;
static void *kLastScrollOffsetKey = &kLastScrollOffsetKey;

static UIViewController *TopViewController(void) {
    UIWindow *keyWindow = nil;
    for (UIWindowScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (scene.activationState == UISceneActivationStateForegroundActive) {
            for (UIWindow *w in scene.windows) {
                if (w.isKeyWindow) { keyWindow = w; break; }
            }
        }
    }
    UIViewController *vc = keyWindow.rootViewController;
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

@interface VideoDownloadHandler : NSObject
+ (instancetype)shared;
- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture;
@end

@implementation VideoDownloadHandler
+ (instancetype)shared {
    static VideoDownloadHandler *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ instance = [[VideoDownloadHandler alloc] init]; });
    return instance;
}

- (AVPlayer *)findPlayerInView:(UIView *)view {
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

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;

    AVPlayer *player = [self findPlayerInView:gesture.view];
    AVAsset *asset = player.currentItem.asset;

    if (![asset isKindOfClass:[AVURLAsset class]]) {
        ShowBannerAlert(@"Download Failed", @"Could not locate direct video stream URL.");
        return;
    }

    NSURL *videoURL = ((AVURLAsset *)asset).URL;
    if (!videoURL) return;

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"BearReborn"
                                                                   message:@"Save this video to Photos?"
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Save Video to Photos" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self downloadAndSaveVideo:videoURL];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    UIViewController *topVC = TopViewController();
    sheet.popoverPresentationController.sourceView = gesture.view;
    sheet.popoverPresentationController.sourceRect = gesture.view.bounds;
    [topVC presentViewController:sheet animated:YES completion:nil];
}

- (void)downloadAndSaveVideo:(NSURL *)url {
    NSURLSessionDownloadTask *task = [[NSURLSession sharedSession] downloadTaskWithURL:url completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        if (error || !location) {
            ShowBannerAlert(@"Download Error", error.localizedDescription ?: @"Failed to download video.");
            return;
        }

        NSString *tempPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.mp4", [NSUUID UUID].UUIDString]];
        NSURL *tempURL = [NSURL fileURLWithPath:tempPath];
        [[NSFileManager defaultManager] moveItemAtURL:location toURL:tempURL error:nil];

        [PHPhotoLibrary requestAuthorization:^(PHAuthorizationStatus status) {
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
                ShowBannerAlert(@"Permission Denied", @"Enable Photos access for Tumblr in Settings.");
            }
        }];
    }];
    [task resume];
}
@end

%hook UIView
- (void)didMoveToWindow {
    %orig;
    if (!self.window) return;

    BOOL hasAVLayer = [self.layer isKindOfClass:[AVPlayerLayer class]];
    if (!hasAVLayer) {
        for (CALayer *sub in self.layer.sublayers) {
            if ([sub isKindOfClass:[AVPlayerLayer class]]) {
                hasAVLayer = YES;
                break;
            }
        }
    }

    if (hasAVLayer && !objc_getAssociatedObject(self, kHasDownloadGestureKey)) {
        self.userInteractionEnabled = YES;
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:[VideoDownloadHandler shared] action:@selector(handleLongPress:)];
        lp.minimumPressDuration = 0.5;
        [self addGestureRecognizer:lp];
        objc_setAssociatedObject(self, kHasDownloadGestureKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
%end

%hook NSObject
- (BOOL)isSponsored {
    if ([NSStringFromClass([self class]) containsString:@"TM"] || [NSStringFromClass([self class]) containsString:@"Tumblr"]) {
        return NO;
    }
    return %orig;
}
- (BOOL)isAdvertisement {
    if ([NSStringFromClass([self class]) containsString:@"TM"] || [NSStringFromClass([self class]) containsString:@"Tumblr"]) {
        return NO;
    }
    return %orig;
}
%end

%hook UICollectionView
- (id)_createPreparedCellForItemAtIndexPath:(NSIndexPath *)indexPath withLayoutAttributes:(UICollectionViewLayoutAttributes *)attributes applyAttributes:(BOOL)applyAttributes isFocused:(BOOL)isFocused notify:(BOOL)notify {
    UICollectionViewCell *cell = %orig;
    NSString *cls = NSStringFromClass([cell class]);
    if ([cls containsString:@"Ad"] || [cls containsString:@"Sponsored"] || [cls containsString:@"Blaze"] || [cls containsString:@"Promoted"]) {
        cell.hidden = YES;
        CGRect frame = cell.frame;
        frame.size.height = 0;
        cell.frame = frame;
    }
    return cell;
}
%end

%hook AVPlayer
- (void)seekToTime:(CMTime)time completionHandler:(void (^)(BOOL finished))completionHandler {
    if (CMTimeCompare(time, kCMTimeZero) == 0 && self.currentItem) {
        CMTime duration = self.currentItem.duration;
        CMTime current = self.currentTime;
        if (CMTIME_IS_VALID(duration) && CMTIME_IS_VALID(current)) {
            Float64 durSec = CMTimeGetSeconds(duration);
            Float64 curSec = CMTimeGetSeconds(current);
            if (durSec > 0 && (durSec - curSec) < 0.5) {
                [self pause];
                if (completionHandler) completionHandler(NO);
                return;
            }
        }
    }
    %orig;
}
%end

%hook UIControl
- (void)sendAction:(SEL)action to:(id)target forEvent:(UIEvent *)event {
    NSString *actionName = NSStringFromSelector(action);
    NSString *accLabel = self.accessibilityLabel.lowercaseString;
    NSString *accId = self.accessibilityIdentifier.lowercaseString;

    BOOL isLikeButton = ([accLabel isEqualToString:@"like"] || [accId containsString:@"likebutton"] || [actionName containsString:@"didTapLike"]);

    if (isLikeButton && ![objc_getAssociatedObject(self, "bear_confirmed") boolValue]) {
        UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"Confirm Like"
                                                                         message:@"Do you want to like this post?"
                                                                  preferredStyle:UIAlertControllerStyleAlert];
        [confirm addAction:[UIAlertAction actionWithTitle:@"Like" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            objc_setAssociatedObject(self, "bear_confirmed", @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [self sendAction:action to:target forEvent:event];
            objc_setAssociatedObject(self, "bear_confirmed", @NO, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }]];
        [confirm addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [TopViewController() presentViewController:confirm animated:YES completion:nil];
        return;
    }
    %orig;
}
%end

%hook UIScrollView
- (BOOL)_scrollToTopIfPossible:(BOOL)animated {
    CGFloat topInset = self.adjustedContentInset.top;
    if (self.contentOffset.y > -topInset + 50.0) {
        objc_setAssociatedObject(self, kLastScrollOffsetKey, [NSValue valueWithCGPoint:self.contentOffset], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return %orig;
    } else {
        NSValue *saved = objc_getAssociatedObject(self, kLastScrollOffsetKey);
        if (saved) {
            [self setContentOffset:[saved CGPointValue] animated:animated];
            objc_setAssociatedObject(self, kLastScrollOffsetKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return YES;
        }
    }
    return %orig;
}
%end
