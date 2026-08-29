- (void)emitQQListTopologyForController:(UIViewController *)controller {
    if (self.qqListTopologyEmitted ||
        ![controller isKindOfClass:UIViewController.class]) {
        return;
    }
    UICollectionView *collection =
        MFObservedQQSessionCollectionViewInView(controller.viewIfLoaded);
    if (collection == nil) {
        return;
    }
    self.qqListTopologyEmitted = YES;
    id delegate = collection.delegate;
    id dataSource = collection.dataSource;
    NSMutableSet<NSString *> *cellClasses = [NSMutableSet set];
    for (UICollectionViewCell *cell in collection.visibleCells) {
        [cellClasses addObject:NSStringFromClass(cell.class)];
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-topology phase=qq-public-topology gate=qq-visible-list collectionClass=%@ delegateClass=%@ dataSourceClass=%@ sections=%ld visibleCells=%lu visibleCellClasses=%@ metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0 URLLogged=0 pathLogged=0 fullPathLogged=0 contentCaptured=0 navigationMutated=0",
          NSStringFromClass(collection.class),
          delegate == nil ? @"" : NSStringFromClass([delegate class]),
          dataSource == nil ? @"" : NSStringFromClass([dataSource class]),
          (long)collection.numberOfSections,
          (unsigned long)collection.visibleCells.count,
          [cellClasses.allObjects sortedArrayUsingSelector:@selector(compare:)]);
    SEL selectionSelector = NSSelectorFromString(
        @"collectionView:didSelectItemAtIndexPath:");
    Class owner = MFObservedMethodOwner(
        object_getClass(delegate), selectionSelector);
    Method method = owner == Nil ? NULL :
        MFObservedDirectMethod(owner, selectionSelector);
    const char *types = method == NULL ? NULL :
        method_getTypeEncoding(method);
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    const void *normalized = implementation == NULL ? NULL :
        MFObservedNormalizedIMP(implementation);
    Dl_info info = {0};
    BOOL located = normalized != NULL && dladdr(normalized, &info) != 0 &&
        info.dli_fname != NULL && info.dli_fbase != NULL &&
        (uintptr_t)normalized >= (uintptr_t)info.dli_fbase;
    NSString *image = located ?
        [[NSString stringWithUTF8String:info.dli_fname]
            lastPathComponent] : @"";
    uint64_t offset = located ?
        (uint64_t)((uintptr_t)normalized -
            (uintptr_t)info.dli_fbase) : 0;
    BOOL contract = delegate != nil && owner != Nil && method != NULL &&
        types != NULL && strcmp(types, "v32@0:8@16@24") == 0 &&
        method_getNumberOfArguments(method) == 4 && located &&
        [image isEqualToString:@"QQ"];
    if (contract && MFObservedOriginalQQCollectionSelect == NULL) {
        MSHookMessageEx(owner, selectionSelector,
            (IMP)MFObservedQQCollectionSelectHook,
            (IMP *)&MFObservedOriginalQQCollectionSelect);
        Method installed = class_getInstanceMethod(owner, selectionSelector);
        MFObservedQQCollectionSelectAdmission = MFObservedIMPMatches(
                (IMP)MFObservedOriginalQQCollectionSelect,
                implementation) && installed != NULL &&
            MFObservedIMPMatches(method_getImplementation(installed),
                (IMP)MFObservedQQCollectionSelectHook);
    }
    NSLog(@"[MeiFlow] platform-quick-reply-adapter event=qq-list-selection-hook phase=qq-public-topology gate=qq-collection-selection owner=%@ types=%@ arguments=%u image=%@ offsetKnown=%d offset=%llu contract=%d admitted=%d observerOnly=1 metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0 URLLogged=0 pathLogged=0 fullPathLogged=0 contentCaptured=0 navigationMutated=0",
          owner == Nil ? @"" : NSStringFromClass(owner),
          types == NULL ? @"" : [NSString stringWithUTF8String:types],
          method == NULL ? 0 : method_getNumberOfArguments(method),
          image,
          located,
          (unsigned long long)offset,
          contract,
          MFObservedQQCollectionSelectAdmission);
}
