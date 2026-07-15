package main

import (
	"flag"
	"strings"
)

type Flags struct {
	MetricsToAvoid string
	HasNoMetrics   bool
}

func (f Flags) GetMetricsToAvoid() []string {
	return strings.Split(f.MetricsToAvoid, ",")
}

func GetFlag() *Flags {
	flags := new(Flags)
	flag.StringVar(&flags.MetricsToAvoid, "avoid-metrics", "", "Permet de définir les métrics a ne pas récupérer")
	flag.BoolVar(&flags.HasNoMetrics, "no-metrics", false, "Permet d'indiquer qu'on ne souhaites pas remonter de métrics")
	flag.Parse()
	return flags
}
