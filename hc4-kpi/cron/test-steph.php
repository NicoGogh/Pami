<?php

// Set timezone
date_default_timezone_set('Pacific/Noumea');

// cURL
$day=date("d");
$month=date("m");
$year=date("y");
$hour=date("H");
$minute=date("i");

#$username	= "CENTREON";
$username	= "NOC-IA_MP";
#$password	= "Centreon1!"; 
$password	= "L8KvYi3xAyN0wWpCgjpB"; 
$type		= "|OPEC|"; 
#$url		= "http://10.112.2.4/html/Log/search.php?head=false&user_name=&type_user_name=&chosen_classes=".$type."&action=zssz&chaine=&sizek=32";
$url		= "https://optnc.kasem.fr/Kasem3/api/VariablesData/1/15319/Current";
#$url		.= "&year=".$year."&month=".$month."&day=".$day."&hour=".$hour."&min=".$minute."&nr=1&what=heures&when=before&chainefreet=";

$ch = curl_init();
curl_setopt($ch, CURLOPT_PROXY, 'http://srv-proxy.intranet.opt:3128');
curl_setopt($ch, CURLOPT_URL, $url);
curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
curl_setopt($ch, CURLOPT_USERPWD, "$username:$password");
curl_setopt($ch, CURLOPT_HTTPAUTH, CURLAUTH_BASIC);
$output = curl_exec($ch);
$info = curl_getinfo($ch);
curl_close($ch);

if(empty($output)) exit('Couldn\'t download the page');
echo $output."\n\n";
print_r($info);


// finding your data

$pattern = '/([0-9]{2}\-[0-9]{2}\-[0-9]{2}\/[0-9]{2} H [0-9]{2})(.*?)[0-9]{2}\-[0-9]{2}\-[0-9]{2}\/[0-9]{2} H [0-9]{2}/';


preg_match_all($pattern, $output, $matches);
//var_dump($matches); // all matches

//echo $output."\n\n";
//print_r($info);
$catch = $matches[0][0];
$catch = preg_replace('/insert\(\'/', '', $catch);
$catch = preg_replace('/<\/script><script language=\'javascript\'>/','',$catch);
$catch = preg_replace('/\^\[\[H\^\[\[J\^_\^\^\^\]\^/', '', $catch);
$catch = preg_replace('/&nbsp;<br>\s+/', "\n", $catch);
$catch = preg_replace('/<p>[\'\)\- ]+/', "\n", $catch);
$catch = preg_replace('/\\\ [0-9]{2}\-[0-9]{2}\-[0-9]{2}\/[0-9]{2} H [0-9]{2}/', '', $catch);
echo "$catch";

$day=date("d");
$month=date("m");
$year=date("y");
$hour=date("H");
$minute=date("i");
$date = $day."-".$month."-".$year." - ".$hour.":".$minute."\n";
echo $date;

$dir	= "/var/lib/centreon/statistics/HC4/";
$file	= "HC4-OPEC.sta";
$fh = fopen($dir.$file, 'w') or die("Impossible d'ouvrir le fichier $dir.$file !");
fwrite($fh, $catch);
fwrite($fh, $date);
fclose($fh);
?>
