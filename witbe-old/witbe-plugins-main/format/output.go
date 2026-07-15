package format

import (
	"fmt"
	"sort"
	"strings"

	"gitlab.intranet.opt/noc/witbe-plugins/enum"
)

func MetricsOutput(metrics map[string]float64) string {
	formatedMetrics := ""

	keys := make([]string, 0, len(metrics))

	for k := range metrics {
		keys = append(keys, k)
	}

	sort.Strings(keys)

	for _, key := range keys {
		formatedMetrics = fmt.Sprintf("%s '%s'=%g;;;;", formatedMetrics, key, metrics[key])
	}

	return strings.TrimSpace(formatedMetrics)
}

func statusOutput(status enum.CentreonStatus, message string) string {
	return fmt.Sprintf("%s: %s", status.String(), message)
}

func PluginOutput(status enum.CentreonStatus, message string) string {
	return statusOutput(status, message)
}

func MetricKey(hostname string, metricKey string) string {
	return fmt.Sprintf("%s#%s", RemoveSpaces(hostname), metricKey)
}
