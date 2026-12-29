// - Trong Cài đặt: chỉ đổi chữ hiển thị ở trang Giới thiệu.
// - Trong app Device Profile: trả về Vendor UUID lấy từ file cấu hình.
// Không ghi đè dữ liệu hệ thống. Xóa file cấu hình là trở lại như cũ.
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *const kConfigPath =
    @"/var/jb/var/mobile/Library/Preferences/com.binhgold.deviceprofile.display.plist";

static NSDictionary<NSString *, NSString *> *gReplacements; // giá trị thật -> giá trị hiển thị
static NSString *gSystemName;
static NSString *gRealVersion;

static NSString *RealValue(NSString *key) {
    static CFTypeRef (*copyAnswer)(CFStringRef);
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *handle = dlopen("/usr/lib/libMobileGestalt.dylib", RTLD_LAZY);
        if (handle) copyAnswer = (CFTypeRef (*)(CFStringRef))dlsym(handle, "MGCopyAnswer");
    });
    if (!copyAnswer) return nil;
    id value = CFBridgingRelease(copyAnswer((__bridge CFStringRef)key));
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static NSString *ConfigString(NSDictionary *config, NSString *key) {
    id value = config[key];
    return ([value isKindOfClass:NSString.class] && [value length] > 0) ? value : nil;
}

static void ReloadConfig(void) {
    NSDictionary *config = [NSDictionary dictionaryWithContentsOfFile:kConfigPath];
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    void (^add)(NSString *, NSString *) = ^(NSString *real, NSString *configKey) {
        NSString *shown = ConfigString(config, configKey);
        if (real.length > 0 && shown) map[real] = shown;
    };
    gRealVersion = RealValue(@"ProductVersion") ?: UIDevice.currentDevice.systemVersion;
    add(UIDevice.currentDevice.name, @"deviceName");
    add(RealValue(@"UserAssignedDeviceName"), @"deviceName");
    add(RealValue(@"MarketingNameString"), @"modelName");
    add(RealValue(@"marketing-name"), @"modelName");
    add(gRealVersion, @"systemVersion");
    gReplacements = map;
    gSystemName = ConfigString(config, @"systemName");
}

static BOOL IsAboutPage(id object) {
    return object && [NSStringFromClass([object class]) containsString:@"About"];
}

static id Replace(id value) {
    if (![value isKindOfClass:NSString.class]) return value;
    return gReplacements[value] ?: value;
}

static void Hook(Class cls, SEL selector, id (^makeBlock)(IMP original)) {
    Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
    if (!method) return;
    IMP replacement = imp_implementationWithBlock(makeBlock(method_getImplementation(method)));
    if (!class_addMethod(cls, selector, replacement, method_getTypeEncoding(method))) {
        method_setImplementation(method, replacement);
    }
}

static void UpdateCell(UITableViewCell *cell) {
    NSString *text = cell.detailTextLabel.text;
    if (text.length == 0) return;
    NSString *shownVersion = gReplacements[gRealVersion] ?: gRealVersion;
    BOOL isVersionRow = [text isEqualToString:gRealVersion] || [text isEqualToString:shownVersion];
    NSString *shown = Replace(text);
    if (![shown isEqualToString:text]) cell.detailTextLabel.text = shown;
    NSString *title = cell.textLabel.text;
    if (isVersionRow && gSystemName && [title containsString:@"iOS"]) {
        cell.textLabel.text = [title stringByReplacingOccurrencesOfString:@"iOS" withString:gSystemName];
    }
}

static NSString *const kDeviceToolCfg =
    @"/var/jb/var/mobile/Library/Preferences/com.example.devicetool.plist";

static NSDictionary *DTLoadConfig(void) {
    return [NSDictionary dictionaryWithContentsOfFile:kDeviceToolCfg] ?: @{};
}

static void HookVendorUUID(void) {
    Hook(UIDevice.class, @selector(identifierForVendor), ^id(IMP original) {
        return ^NSUUID *(UIDevice *self) {
            NSString *raw = ConfigString(DTLoadConfig(), @"VendorUUID");
            NSUUID *custom = raw ? [[NSUUID alloc] initWithUUIDString:raw] : nil;
            return custom ?: ((NSUUID *(*)(id, SEL))original)(self, @selector(identifierForVendor));
        };
    });
    NSDictionary *cfg = DTLoadConfig();
    NSLog(@"[DeviceTool] bundle=%@ machine=%@ uuid=%@",
          NSBundle.mainBundle.bundleIdentifier, cfg[@"Machine"], cfg[@"VendorUUID"]);
}

__attribute__((constructor)) static void Start(void) {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.Preferences"]) {
            HookVendorUUID();
            return;
        }

        ReloadConfig();

        Class list = objc_getClass("PSListController");
        Hook(list, @selector(viewWillAppear:), ^id(IMP original) {
            return ^(UIViewController *self, BOOL animated) {
                if (IsAboutPage(self)) ReloadConfig();
                ((void (*)(id, SEL, BOOL))original)(self, @selector(viewWillAppear:), animated);
            };
        });

        SEL readValue = NSSelectorFromString(@"readPreferenceValue:");
        Hook(list, readValue, ^id(IMP original) {
            return ^id(id self, id specifier) {
                id value = ((id (*)(id, SEL, id))original)(self, readValue, specifier);
                return IsAboutPage(self) ? Replace(value) : value;
            };
        });

        SEL cellForRow = @selector(tableView:cellForRowAtIndexPath:);
        Hook(list, cellForRow, ^id(IMP original) {
            return ^id(id self, UITableView *table, NSIndexPath *path) {
                UITableViewCell *cell = ((id (*)(id, SEL, id, id))original)(self, cellForRow, table, path);
                if (IsAboutPage(self)) UpdateCell(cell);
                return cell;
            };
        });

        SEL getter = NSSelectorFromString(@"performGetter");
        SEL targetSelector = NSSelectorFromString(@"target");
        Hook(objc_getClass("PSSpecifier"), getter, ^id(IMP original) {
            return ^id(id self) {
                id value = ((id (*)(id, SEL))original)(self, getter);
                if (![self respondsToSelector:targetSelector]) return value;
                id target = ((id (*)(id, SEL))objc_msgSend)(self, targetSelector);
                return IsAboutPage(target) ? Replace(value) : value;
            };
        });
    }
}
