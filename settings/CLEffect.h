/*
Copyright (C) 2014 Reed Weichler

This file is part of Cylinder.

Cylinder is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

Cylinder is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with Cylinder.  If not, see <http://www.gnu.org/licenses/>.
*/

#import <Foundation/Foundation.h>

/// An effect script in one of /Library/Cylinder's folders.
@interface CLEffect : NSObject

@property (nonatomic, copy, readonly) NSString *name;
@property (nonatomic, copy, readonly) NSString *directory;
/// The tweak could not run it.
@property (nonatomic, assign, getter=isBroken) BOOL broken;

- (instancetype)initWithName:(NSString *)name directory:(NSString *)directory;
/// Whether `dictionary`, from the settings or the tweak's error file, names this effect.
- (BOOL)matchesDictionary:(NSDictionary *)dictionary;

@end
