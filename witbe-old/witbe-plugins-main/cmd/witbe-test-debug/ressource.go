package main

type RessourceBody struct {
	Resources Ressources `json:"resources"`
}

type Ressources []Ressource

func (ressources Ressources) SendDataToCentreon(centreonClient CentreonClient) {
	if len(ressources) > 0 {
		ressourceBody := RessourceBody{
			Resources: ressources,
		}
		centreonClient.PostRessources(ressourceBody)
	}
}

type Ressource struct {
	Status          int    `json:"status"`
	Id              int    `json:"id"`
	Type            string `json:"type"`
	Parent          Parent `json:"parent"`
	Output          string `json:"output"`
	PerformanceData string `json:"performance_data"`
}

type Parent struct {
	Id int `json:"id"`
}
