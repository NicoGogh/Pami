package main

import (
	"fmt"
)

type CentreonHostResponse struct {
	Result Hosts `json:"result"`
}

type Hosts []Host

func (hosts Hosts) GetHostId(hostName string) (int, error) {
	for _, host := range hosts {
		if host.Alias == hostName || host.DisplayName == hostName {
			return host.Id, nil
		}
	}
	return 0, fmt.Errorf("host %s introuvable", hostName)
}

func (hosts Hosts) GetServiceId(hostName string, serviceName string) (int, error) {
	hostId, err := hosts.GetHostId(hostName)
	if err != nil {
		return 0, err
	}
	for _, host := range hosts {
		if host.Id == hostId {
			serviceId, err := host.Services.getServiceId(serviceName)
			if err != nil {
				continue
			}
			return serviceId, nil
		}
	}
	return 0, fmt.Errorf("service %s introuvable, pour l'hôte : %s", serviceName, hostName)
}

type Host struct {
	Id          int      `json:"id"`
	Alias       string   `json:"alias"`
	DisplayName string   `json:"display_name"`
	Services    Services `json:"services"`
}

type Services []Service

func (services Services) getServiceId(serviceName string) (int, error) {
	for _, service := range services {
		if service.DisplayName == serviceName {
			return service.Id, nil
		}
	}

	return 0, fmt.Errorf("service %s introuvable", serviceName)
}

type Service struct {
	Id          int    `json:"id"`
	Description string `json:"description"`
	DisplayName string `json:"display_name"`
	State       int    `json:"state"`
}
