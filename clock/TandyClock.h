#import <UIKit/UIKit.h>

/* Runs inside SpringBoard, supplied by a compatible, existing tweak loader.
   This module does not supply a loader or a method to obtain system privileges. */
@interface TandyClock : UIView
+ (void)layoutInHost:(UIView *)host timeView:(UIView *)timeView;
+ (void)detachFromHost:(UIView *)host;
@end
