// - Trong Cài đặt: chỉ đổi chữ hiển thị ở trang Giới thiệu.
// - Trong app Device Profile: trả về Vendor UUID lấy từ file cấu hình.
// - Trong app được chọn: đổi tên thiết bị, tên iOS và phiên bản đọc qua UIDevice.
// Không ghi đè dữ liệu hệ thống. Xóa file cấu hình là trở lại như cũ.
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

static NSArray<NSString *> *PreferencePaths(NSString *name) {
    return @[
        [@"/var/jb/var/mobile/Library/Preferences/" stringByAppendingString:name],
        [@"/var/mobile/Library/Preferences/" stringByAppendingString:name]
    ];
}

static NSDictionary<NSString *, NSString *> *gByIdentifier; // mã dòng -> giá trị hiển thị
static BOOL gConfigFound;
static BOOL gAboutOpened;
static NSUInteger gChanges;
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

static NSDictionary *DisplayConfig(void) {
    for (NSString *path in PreferencePaths(@"com.binhgold.deviceprofile.display.plist")) {
        NSDictionary *config = [NSDictionary dictionaryWithContentsOfFile:path];
        if (config) return config;
    }
    return nil;
}

static void ReloadConfig(void) {
    NSDictionary *config = DisplayConfig();
    gConfigFound = config != nil;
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

    NSMutableDictionary *byIdentifier = [NSMutableDictionary dictionary];
    byIdentifier[@"ProductModelName"] = ConfigString(config, @"modelName");
    byIdentifier[@"ProductVersion"] = ConfigString(config, @"systemVersion");
    byIdentifier[@"SW_VERSION_SPECIFIER"] = ConfigString(config, @"systemVersion");
    gByIdentifier = byIdentifier;
}

// Ghi trạng thái để app Device Profile hiển thị. Không ghi giá trị nào của máy.
static void WriteStatus(void) {
    NSDictionary *status = @{
        @"updatedAt": NSDate.date,
        @"configFound": @(gConfigFound),
        @"aboutOpened": @(gAboutOpened),
        @"changes": @(gChanges)
    };
    BOOL saved = NO;
    for (NSString *path in PreferencePaths(@"com.binhgold.deviceprofile.status.plist")) {
        saved = [status writeToFile:path atomically:YES] || saved;
    }
    if (!saved) {
        [NSUserDefaults.standardUserDefaults setObject:status forKey:@"DeviceProfileStatus"];
    }
    NSLog(@"[DeviceProfile] config=%d about=%d changes=%lu", gConfigFound, gAboutOpened, (unsigned long)gChanges);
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

static void CollectLabels(UIView *view, NSMutableArray<UILabel *> *labels) {
    for (UIView *child in view.subviews) {
        if ([child isKindOfClass:UILabel.class]) [labels addObject:(UILabel *)child];
        CollectLabels(child, labels);
    }
}

static NSString *RowIdentifier(UITableViewCell *cell) {
    SEL specifierSelector = NSSelectorFromString(@"specifier");
    SEL identifierSelector = NSSelectorFromString(@"identifier");
    if (![cell respondsToSelector:specifierSelector]) return nil;
    id specifier = ((id (*)(id, SEL))objc_msgSend)(cell, specifierSelector);
    if (![specifier respondsToSelector:identifierSelector]) return nil;
    id identifier = ((id (*)(id, SEL))objc_msgSend)(specifier, identifierSelector);
    return [identifier isKindOfClass:NSString.class] ? identifier : nil;
}

static void SetText(UILabel *label, NSString *text, UITableViewCell *cell) {
    if (text.length == 0 || [label.text isEqualToString:text]) return;
    label.text = text;
    gChanges++;
    [cell setNeedsLayout];
}

static void UpdateCell(UITableViewCell *cell) {
    if (!cell) return;
    NSString *identifier = RowIdentifier(cell);
    NSString *shownVersion = gReplacements[gRealVersion] ?: gRealVersion;
    BOOL isVersionRow = [identifier isEqualToString:@"SW_VERSION_SPECIFIER"] ||
                        [identifier isEqualToString:@"ProductVersion"];

    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    CollectLabels(cell, labels);
    for (UILabel *label in labels) {
        if (label == cell.textLabel || label.text.length == 0) continue;
        if ([label.text isEqualToString:gRealVersion] || [label.text isEqualToString:shownVersion]) {
            isVersionRow = YES;
        }
        SetText(label, Replace(label.text), cell);
    }

    NSString *byIdentifier = identifier ? gByIdentifier[identifier] : nil;
    if (byIdentifier && cell.detailTextLabel.text.length > 0) {
        SetText(cell.detailTextLabel, byIdentifier, cell);
    }

    // Chỉ thay khi tiêu đề chưa có tên mới, vì tên mới có thể chứa chữ "iOS".
    NSString *title = cell.textLabel.text;
    if (isVersionRow && gSystemName && ![title containsString:gSystemName] && [title containsString:@"iOS"]) {
        SetText(cell.textLabel, [title stringByReplacingOccurrencesOfString:@"iOS" withString:gSystemName], cell);
    }
}

static void UpdateVisibleCells(id controller) {
    SEL tableSelector = NSSelectorFromString(@"table");
    if (![controller respondsToSelector:tableSelector]) return;
    id table = ((id (*)(id, SEL))objc_msgSend)(controller, tableSelector);
    if (![table isKindOfClass:UITableView.class]) return;
    for (UITableViewCell *cell in ((UITableView *)table).visibleCells) UpdateCell(cell);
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

static void HookDeviceString(SEL selector, NSString *shown) {
    if (!shown) return;
    Hook(UIDevice.class, selector, ^id(IMP original) {
        return ^NSString *(UIDevice *self) { return shown; };
    });
}

// Chỉ chạy trong những app người dùng đã chọn.
static void HookSelectedApp(NSString *bundleID) {
    NSDictionary *config = DisplayConfig();
    NSArray *apps = config[@"apps"];
    if (![apps isKindOfClass:NSArray.class] || ![apps containsObject:bundleID]) return;
    HookDeviceString(@selector(name), ConfigString(config, @"deviceName"));
    HookDeviceString(@selector(systemName), ConfigString(config, @"systemName"));
    HookDeviceString(@selector(systemVersion), ConfigString(config, @"systemVersion"));
}

__attribute__((constructor)) static void Start(void) {
    @autoreleasepool {
        NSString *bundleID = NSBundle.mainBundle.bundleIdentifier;
        if ([bundleID isEqualToString:@"com.binhgold.deviceprofile"]) {
            HookVendorUUID();
            return;
        }
        if (![bundleID isEqualToString:@"com.apple.Preferences"]) {
            if (bundleID && ![bundleID hasPrefix:@"com.apple."]) HookSelectedApp(bundleID);
            return;
        }

        ReloadConfig();
        WriteStatus();

        Class list = objc_getClass("PSListController");
        Hook(list, @selector(viewWillAppear:), ^id(IMP original) {
            return ^(UIViewController *self, BOOL animated) {
                if (IsAboutPage(self)) ReloadConfig();
                ((void (*)(id, SEL, BOOL))original)(self, @selector(viewWillAppear:), animated);
            };
        });

        // iOS nạp một số dòng sau khi trang đã hiện, nên cập nhật lại sau mỗi lần sắp xếp.
        Hook(list, @selector(viewDidLayoutSubviews), ^id(IMP original) {
            return ^(UIViewController *self) {
                ((void (*)(id, SEL))original)(self, @selector(viewDidLayoutSubviews));
                if (IsAboutPage(self)) UpdateVisibleCells(self);
            };
        });

        Hook(list, @selector(viewDidAppear:), ^id(IMP original) {
            return ^(UIViewController *self, BOOL animated) {
                ((void (*)(id, SEL, BOOL))original)(self, @selector(viewDidAppear:), animated);
                if (!IsAboutPage(self)) return;
                gAboutOpened = YES;
                UpdateVisibleCells(self);
                WriteStatus();
                __weak UIViewController *weakSelf = self;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                    if (!weakSelf) return;
                    UpdateVisibleCells(weakSelf);
                    WriteStatus();
                });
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
