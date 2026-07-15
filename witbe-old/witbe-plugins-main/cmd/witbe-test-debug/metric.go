package main

import (
	"fmt"
	"slices"
	"strings"

	"gitlab.intranet.opt/noc/witbe-plugins/enum"
	"gitlab.intranet.opt/noc/witbe-plugins/format"
)

type WitbeMetricsResponse struct {
	Scenario Scenario `json:"scenario"`
}

type Scenario struct {
	Path Paths `json:"path"`
}

type Paths []Path

func (paths Paths) GetKpis(metricsToAvoid []string) kpis {
	kpis := kpis{}
	sameKey := map[string]int{}
	for _, path := range paths {
		nestedKpis := path.GetKpis(metricsToAvoid)
		for key, value := range nestedKpis {
			kpis.addKpis(&sameKey, key, value)
		}
	}
	return kpis
}

func (paths Paths) GetStatus() map[string]StatusDetails {
	status := map[string]StatusDetails{}
	for _, path := range paths {
		nestedStatus := path.GetStatus()
		for key, value := range nestedStatus {
			status[key] = value
		}
	}
	return status
}

func (paths Paths) GetStatusAndMessage(report *Report) (int, string) {
	statusCode := enum.OK.Code()
	message := ""

	combinedStatus := paths.GetStatus()

	for key, statusDetail := range combinedStatus {
		var err error = nil
		message = format.ConcatMessageWithSeparator(message, fmt.Sprintf("%s(%s)", key, statusDetail.value), ",")
		statusCode, err = format.GetValidStatusCode(statusCode, statusDetail.statusCode)
		if err != nil {
			report.addUnknowErrorCode(err.Error())
		}
	}

	if len(message) == 0 {
		message = "Dernier test effectué OK"
	}

	return statusCode, message
}

type Path struct {
	Context          string           `json:"context,omitempty"`
	Name             string           `json:"name"`
	Out              string           `json:"out"`
	Kpis             map[string]any   `json:"kpis,omitempty"`
	InputParameters  InputParameters  `json:"input_parameters"`
	OutputParameters OutputParameters `json:"output_parameters"`
	Path             Paths            `json:"path,omitempty"`
}

func (path Path) GetKpis(metricsToAvoid []string) kpis {
	kpis := kpis{}
	name := strings.ReplaceAll(path.GetName(), " ", "")
	// map used for managing index for each existing key of kpis
	sameKey := map[string]int{}

	for key, value := range path.Kpis {
		if slices.Contains(metricsToAvoid, key) {
			continue
		}
		var floatValue *float64
		if v, ok := value.(float64); ok {
			floatValue = &v
		}
		if v, ok := value.(bool); ok {
			boolFloat := format.GetFloatValueFromBool(v)
			floatValue = &boolFloat
		}

		if floatValue != nil {
			metricKey := format.MetricKey(name, key)
			kpis.addKpis(&sameKey, metricKey, *floatValue)
		}
	}
	// used for recursion
	for _, p := range path.Path {
		nestedKpis := p.GetKpis(metricsToAvoid)
		for key, value := range nestedKpis {
			kpis.addKpis(&sameKey, key, value)
		}
	}

	return kpis
}

type kpis map[string]float64

func (k *kpis) addKpis(sameKeyRegister *map[string]int, metricKey string, value float64) {
	kpis := *k
	sameKey := *sameKeyRegister
	// check if key exist in kpis, if true add index before metricKey else no index
	if _, exist := kpis[metricKey]; exist {
		var indexToUse int
		if index, exist := sameKey[metricKey]; exist {
			indexToUse = index + 1
		} else {
			indexToUse = 1
		}
		sameKey[metricKey] = indexToUse
		kpis[fmt.Sprintf("%d-%s", indexToUse, metricKey)] = value
	} else {
		kpis[metricKey] = value
	}
}

func (path Path) GetStatus() map[string]StatusDetails {
	// kpis to use for get the status
	kpiToChecks := []string{"sanityCheck", "serviceAvailability"}

	status := map[string]StatusDetails{}

	for _, kpi := range kpiToChecks {
		if _, exist := path.Kpis[kpi]; exist {
			if path.Kpis[kpi] == false {
				returnCode := enum.CRITICAL.Code()
				if path.OutputParameters.ReturnCode != enum.OK.Code() {
					returnCode = path.OutputParameters.ReturnCode
				}
				status[path.GetName()] = StatusDetails{
					statusCode: returnCode,
					value:      path.OutputParameters.Status,
				}
			}
		}
	}

	for _, p := range path.Path {
		nestedStatus := p.GetStatus()
		for key, value := range nestedStatus {
			status[key] = value
		}
	}

	return status
}

func (path Path) GetName() string {
	if path.Name != "" {
		return path.Name
	}

	if path.InputParameters.Label != "" {
		return path.InputParameters.Label
	}
	return "unknow"
}

type InputParameters struct {
	Label string `json:"label"`
}

type OutputParameters struct {
	Kpis       map[string]any `json:"kpis,omitempty"`
	Status     string         `json:"status"`
	ReturnCode int            `json:"returncode"`
}

type StatusDetails struct {
	statusCode int
	value      string
}
