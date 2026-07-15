<?php

// Set timezone
date_default_timezone_set('Pacific/Noumea');

// cURL
$day=date("d");
$month=date("m");
$year=date("y");
$hour=date("H") - 1;
$minute=date("i");

$username	= "CENTREON";
$password	= "Centreon1!"; 
$type		= "|OPTR|"; 
//$size		= "150";
$size		= "300";
$url		= "http://10.112.2.4/html/Log/search.php?head=false&user_name=&type_user_name=&chosen_classes=".$type."&action=zssz&chaine=&sizek=".$size;
$url		.= "&year=".$year."&month=".$month."&day=".$day."&hour=".$hour."&min=".$minute."&nr=1&what=heures&when=after&chainefreet=";
//echo $url."\n";

$ch = curl_init();
curl_setopt($ch, CURLOPT_PROXY, '');
curl_setopt($ch, CURLOPT_URL, $url);
curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
curl_setopt($ch, CURLOPT_USERPWD, "$username:$password");
curl_setopt($ch, CURLOPT_HTTPAUTH, CURLAUTH_BASIC);
$output = curl_exec($ch);
$info = curl_getinfo($ch);
curl_close($ch);
//print $output."\n";

if(empty($output)) exit('Couldn\'t download the page');

// finding your data
//$pattern = '/\^\[\[H\^\[\[J\^_\^\^\^\]\^(.*?)OBSERVATION DE TRAFIC/';

$pattern['Z'] = '/CLASSE\s+Z(.*?)CLASSE\s+C/';
$pattern['C'] = '/CLASSE\s+C(.*?)CLASSE\s+F/';
$pattern['F'] = '/CLASSE\s+F(.*?)CLASSE\s+R/';
$pattern['R'] = '/CLASSE\s+R(.*)CLASSE\s+T/';
$pattern['T'] = '/CLASSE\s+T(.*?)CLASSE\s+H/';
$pattern['H'] = '/CLASSE\s+H(.*?)CLASSE\s+S/';
$pattern['S'] = '/CLASSE\s+S(.*?)CLASSE\s+D/';
$pattern['D'] = '/CLASSE\s+D(.*?)CLASSE\s+I/';
$pattern['I'] = '/CLASSE\s+I(.*?)FIN ARCHIVAGE COMPTEURS HORAIRES/';

foreach ($pattern as $key => $value) {
  #print $pattern[$key]."-$key-\n";
  unset($matches);




preg_match_all($pattern[$key], $output, $matches);
//var_dump($matches); // all matches

//echo $output."\n\n";
//print_r($matches);
$catch = $matches[0][0]."\n";

//$catch = preg_replace('/insert\(\'/', '', $catch);
//$catch = preg_replace('/\^\[\[H\^\[\[J\^_\^\^\^\]\^/', '', $catch);
$catch = preg_replace('/&nbsp;<br>/', "\n", $catch);
$catch = preg_replace('/<br> &nbsp; <br>/', "\n", $catch);
//$catch = preg_replace('/&nbsp;<br>          /', "\n", $catch);
//$catch = preg_replace('/<p>\'\)-          /', "\n", $catch);
//$catch = preg_replace('/<p>\'\)/', '', $catch);
$catch = str_replace('\ ', '', $catch);
//echo "$catch";

$day=date("d");
$month=date("m");
$year=date("y");
$hour=date("H");
$minute=date("i");
$date = $day."-".$month."-".$year." - ".$hour.":".$minute."\n";
//echo $date;

$dir	= "/var/lib/centreon/statistics/HC4/";
$file	= "HC4-OPTR-CLASSE_".$key.".sta";
$fh = fopen($dir.$file, 'w') or die("Impossible d'ouvrir le fichier $dir.$file !");
//fwrite($fh, "CLASSE C:");
fwrite($fh, $catch);
fwrite($fh, $date);
fclose($fh);

}
?>
