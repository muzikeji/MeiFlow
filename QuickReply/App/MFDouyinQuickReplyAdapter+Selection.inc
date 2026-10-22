- (void)observeDouyinSelectionWithController:(id)controller
                                    tableView:(UITableView *)tableView
                                    indexPath:(NSIndexPath *)indexPath {
    self.latestDouyinListController = controller;
    self.pendingDouyinIndexPath = indexPath;
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    self.pendingAvatarData = MFObservedDouyinAvatarDataFromExactCell(cell);
    self.pendingDouyinListIdentity = nil;
    if (indexPath.section == 0) {
        Class listClass = NSClassFromString(MFObservedDouyinListController);
        NSArray *chatList = MFObservedInvokeObjectGetter(
            controller, listClass, @"chatList", @"AwemeCore",
            MFObservedDouyinChatListOffset);
        if ([chatList isKindOfClass:NSArray.class] &&
            indexPath.row >= 0 &&
            (NSUInteger)indexPath.row < chatList.count) {
            id model = chatList[(NSUInteger)indexPath.row];
            self.pendingDouyinListIdentity =
                MFObservedDouyinSessionIDFromModel(model);
            NSData *modelAvatar =
                MFObservedDouyinAvatarDataFromModel(model);
            if (modelAvatar.length > 0) {
                self.pendingAvatarData = modelAvatar;
            }
        }
    }
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-selection-bound rowValid=%d sessionIDPresent=%d modelAvatarPresent=%d identityLogged=0 avatarBytesLogged=0",
          indexPath.section == 0,
          self.pendingDouyinListIdentity.length > 0,
          self.pendingAvatarData.length > 0);
}
