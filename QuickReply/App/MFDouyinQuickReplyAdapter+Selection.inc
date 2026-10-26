- (void)observeDouyinSelectionWithController:(id)controller
                                    tableView:(UITableView *)tableView
                                    indexPath:(NSIndexPath *)indexPath {
    self.runtime.latestDouyinListController = controller;
    self.runtime.pendingDouyinIndexPath = indexPath;
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    self.runtime.pendingAvatarData = MFObservedDouyinAvatarDataFromExactCell(cell);
    self.runtime.pendingDouyinListIdentity = nil;
    if (indexPath.section == 0) {
        Class listClass = NSClassFromString(MFObservedDouyinListController);
        NSArray *chatList = MFObservedInvokeObjectGetter(
            controller, listClass, @"chatList", @"AwemeCore",
            MFObservedDouyinChatListOffset);
        if ([chatList isKindOfClass:NSArray.class] &&
            indexPath.row >= 0 &&
            (NSUInteger)indexPath.row < chatList.count) {
            id model = chatList[(NSUInteger)indexPath.row];
            self.runtime.pendingDouyinListIdentity =
                MFObservedDouyinSessionIDFromModel(model);
            NSData *modelAvatar =
                MFObservedDouyinAvatarDataFromModel(model);
            if (modelAvatar.length > 0) {
                self.runtime.pendingAvatarData = modelAvatar;
            }
        }
    }
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-selection-bound rowValid=%d sessionIDPresent=%d modelAvatarPresent=%d identityLogged=0 avatarBytesLogged=0",
          indexPath.section == 0,
          self.runtime.pendingDouyinListIdentity.length > 0,
          self.runtime.pendingAvatarData.length > 0);
}
