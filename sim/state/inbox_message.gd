class_name InboxMessage
extends RefCounted

var id: int
var text: String
var kind: String                      ## info, staff, hunger, fence, otter, oxygen, poach, net, cancel, noshow, expired
var day: int
var minute: float
var is_read := false
