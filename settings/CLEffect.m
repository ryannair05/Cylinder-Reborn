#import "CLEffect.h"
#import "../Defines.h"

@implementation CLEffect

- (instancetype)initWithName:(NSString *)name directory:(NSString *)directory
{
    if (self = [super init]) {
        _name = [name copy];
        _directory = [directory copy];
    }
    return self;
}

- (BOOL)matchesDictionary:(NSDictionary *)dictionary
{
    return [_name isEqual:dictionary[PrefsEffectKey]] && [_directory isEqual:dictionary[PrefsEffectDirKey]];
}

@end
