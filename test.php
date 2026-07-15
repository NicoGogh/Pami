<?php

// Parse command line options
$options = getopt("H:k:w:c:u:");

// Validate required options
if (!isset($options['H']) || !isset($options['k']) || !isset($options['w']) || !isset($options['c']) || !isset($options['u'])) {
    echo "Missing required options. Usage: -H <host> -k <index> -w <warning> -c <critical> -u <unit>\n";
    exit(1);
}

// Extract option values
$host = $options['H'];
$indexes = explode(',', $options['k']);
$warningValues = explode(',', $options['w']);
$criticalValues = explode(',', $options['c']);
$units = explode(',', $options['u']);

#foreach (array_keys($units,'na') as $key) {
#   $units[$key]
#
#}

// Initialize cURL
$ch = curl_init();

// Set the URL for the XML file
$url = "http://$host/";

// Set cURL options
curl_setopt($ch, CURLOPT_URL, $url);
curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
curl_setopt($ch, CURLOPT_HEADER, false);

// Disable proxy
curl_setopt($ch, CURLOPT_PROXY, '');

// Execute the request and retrieve the XML content
$xmlContent = curl_exec($ch);

// Check if the request was successful
if ($xmlContent === false) {
    echo "Failed to retrieve XML file.\n";
    exit(1);
}

// Close the cURL resource
curl_close($ch);

// echo "$xmlContent";

// Parse the XML content
$xml = simplexml_load_string($xmlContent);

// Initialize variables for status and output
$status = 'OK';
$output = '';
$return_status = 0;

// Process requested indexes
foreach ($indexes as $index) {
    $items = $xml->xpath('//Item');
        $count = 0;
    if (isset($items[$index])) {
        $item = $items[$index];
        $unit = $units[$count];
        $count += 1 ;
        $name = (string) $item->Label;
        $value = (float) $item->Value;
        $output .= "{$name}: {$value} {$unit} - ";
    }
}

// Remove trailing dash and space from the output string
$output = rtrim($output, ' - ');

// Build the performance data string
$performanceData = '';
foreach ($indexes as $index) {
    $items = $xml->xpath('//Item');
        $count = 0;

   if (isset($items[$index])) {

       $item = $items[$index];
        $unit = $units[$count];

$warningValue = $warningValues[$count];
$criticalValue = $criticalValues[$count];

        $count += 1 ;
        $name = str_replace(' ', '_', (string) $item->Label);
        $value = (float) $item->Value;
#        $performanceData .= "{$name}={$value} {$unit};{$warningValue};{$criticalValue};";
        $performanceData .= "{$name}={$value}{$unit};{$warningValue};{$criticalValue};; ";
    }
}

// Remove trailing space from the performance data string
$performanceData = rtrim($performanceData);

// Check against warning and critical values
foreach ($indexes as $index) {
    $items = $xml->xpath('//Item');
    if (isset($items[$index])) {
       $count = 0;

       $value = (float) $items[$index]->Value;
$warningValue = $warningValues[$count];
$criticalValue = $criticalValues[$count];

        $count += 1 ;
        if ($value >= $criticalValue) {
            $status = 'CRITICAL';
$return_status=2;
            break;
        } elseif ($value >= $warningValue) {
            if ($status !== 'CRITICAL') {
                $status = 'WARNING';
$return_status=1;
            }
        }
    }
}

echo "{$status}: {$output} - |{$performanceData}\n";
return $return_status;



