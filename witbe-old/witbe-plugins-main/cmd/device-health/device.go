package main

import (
	"fmt"
	"strconv"

	"gitlab.intranet.opt/noc/witbe-plugins/enum"
	"gitlab.intranet.opt/noc/witbe-plugins/format"
)

type WitbeDeviceResponse struct {
	Devices Devices
}

type Devices []Device

func (devices Devices) GetPluginOutput() string {
	status, message := devices.GetStatusAndMessage()
	return format.PluginOutput(enum.CentreonStatus(status), message)
}

func (devices Devices) GetStatusAndMessage() (int, string) {
	devicesStatus := enum.OK.Code()
	devicesMessage := ""

	for _, device := range devices {
		deviceStatus, deviceMessage := device.GetStatusAndMessage()
		if deviceStatus > devicesStatus {
			devicesStatus = deviceStatus
		}

		if deviceMessage != "" {
			if devicesMessage != "" {
				devicesMessage = fmt.Sprintf("%s, %s", devicesMessage, deviceMessage)
			} else {
				devicesMessage = deviceMessage
			}
		}
	}

	if devicesStatus == enum.OK.Code() {
		devicesMessage = "Tout les devices sont OK"
	}

	if len(devices) == 0 {
		devicesStatus = enum.CRITICAL.Code()
		devicesMessage = "Aucun device Witbe"
	}

	return devicesStatus, devicesMessage
}

type Device struct {
	Id     string       `json:"id"`
	Name   string       `json:"name"`
	Uuid   string       `json:"uuid"`
	Locked bool         `json:"locked"`
	Status DeviceStatus `json:"status"`
}

func (device Device) GetStatusAndMessage() (int, string) {
	status := enum.OK.Code()
	message := ""

	if device.Status.OperationalStatus.Name != "Active" {
		status = enum.CRITICAL.Code()
		message = fmt.Sprintf("%soperationalStatus=%s,", message, device.Status.OperationalStatus.Name)
	}
	if device.Locked {
		message = fmt.Sprintf("%sLocked=%s,", message, strconv.FormatBool(device.Locked))
		if status < enum.WARNING.Code() {
			status = enum.WARNING.Code()
		}
	}
	if status == enum.OK.Code() {
		return status, ""
	} else {
		message = fmt.Sprintf("%s(%s)", device.Name, message)
		format.ReplaceLastOccurence(&message, ",", "")
		return status, message
	}
}

type DeviceStatus struct {
	OperationalStatus StatusDetails `json:"operational_status"`
}

type StatusDetails struct {
	Id   string `json:"id"`
	Name string `json:"name"`
}
