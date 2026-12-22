package main

import "golang.org/x/sys/windows"

func winWiFi(index int) bool {
	row := windows.MibIfRow2{InterfaceIndex: uint32(index)}
	return windows.GetIfEntry2Ex(windows.MibIfEntryNormal, &row) == nil && row.Type == windows.IF_TYPE_IEEE80211
}
