#import "TandyClock.h"

@interface CSProminentDisplayView : UIView
@property (nonatomic, readonly) UIView *timeView;
@end

%hook CSProminentDisplayView
- (void)layoutSubviews {
    %orig;
    if ([self respondsToSelector:@selector(timeView)]) {
        [TandyClock layoutInHost:self timeView:self.timeView];
    }
}
- (void)didMoveToWindow {
    %orig;
    if (!self.window) [TandyClock detachFromHost:self];
    else [self setNeedsLayout];
}
%end

/* Deliberately no setup in %ctor. Private view availability is checked by
   Logos, and all UIKit work starts from the actual clock's layout callback. */
