<?php

$optionsList = [
    'short' => 'l::x::t::p:m::',
    'long' => [
        
    ]
];
$options = getopt($optionsList['short'], $optionsList['long']);


// defaults
$levels = [];
$exclude = [];
$mode = 'main';
$logType = 'main';
$targetPath = '';
// process options
foreach($options as $key=>$option) {
    switch ($key) {
        case 'm': // mode
            $mode = empty($option) ? $mode : $option;
            break;
        case 'l': // levels
            $levels = empty($option) ? $levels : explode(',', $option);
            break;
        case 'x': // exclude
            $exclude = empty($option) ? $exclude : explode(',', $option);
            break;
        case 't': // type
            $logType = empty($option) ? $logType : $option;
            break;
        case 'p': // path
            try {
                $targetPath = $option;
                if (!file_exists($targetPath)) {
                    throw new Exception("File $targetPath does not exist.");
                }
                elseif(!is_readable($targetPath)) {
                    throw new Exception("File $targetPath is not readable.");
                }
            } catch(Exception $e) {
                echo "Error: {$e->getMessage()}";
            }
            break;
    }
}

switch ($logType) {
    case 'main':
        $spec = [
            'pregPattern' => '/^([0-9]+) ([a-z]+)/',
            'indexLineNum' => 1,
            'indexLineLevel' => 2,
        ];
        break;
    default:
        throw new Exception('Invalid pattern or no pattern specified.');
        break;
}

$file = file($targetPath);


// var_export(findInvalidLevels($exclude, array_keys(listLevels($file, $spec))));
// return;

if ( $diff = findInvalidLevels( $levels, array_keys(listLevels($file, $spec)) ) ) {
    $diff = implode("\n  ", $diff);
    echo "Invalid level specification!\nThe following levels were specified, but are not present on any line in the file:\n  ${diff}\n";
    echo "Run this script with --list to see valid levels.\n";
    return false;
}
elseif ( $diff = findInvalidLevels( $exclude, array_keys(listLevels($file, $spec)) ) ) {
    $diff = implode("\n  ", $diff);
    echo "Invalid exclusion specification!\nThe following levels were specified, but are not present on any line in the file: \n  ${diff}\n";
    echo "Run this script with --list to see valid levels.\n";
    return false;
}

switch (strtolower($mode)) {
    case 'main':
        while(($line = array_shift($file))) {
            $lineArray = [];
            preg_match($spec['pregPattern'], $line, $lineArray);
            $num = $lineArray[$spec['indexLineNum']];
            $level = $lineArray[$spec['indexLineLevel']];
            if (!empty($levels) && !in_array($level, $levels)) {continue;}
            elseif(in_array($level,$exclude)) {continue;}
            else {echo $line;}
        }
        break;
    case 'list':
    case 'listlevels':
        $totalLevels = listLevels($file, $spec);
        foreach($totalLevels as $name=>$count) {
            printf("%10s: %s\n", $name, number_format($count));
        }
        break;
    default:
        # code...
        break;
}

function listLevels($file, $spec) {
    $totalLevels = [];
    while(($line = array_shift($file))) {
        $lineArray = [];
        preg_match($spec['pregPattern'], $line, $lineArray);
        $level = $lineArray[$spec['indexLineLevel']];
        if (!array_key_exists($level, $totalLevels)) {
            $totalLevels[$level] = 1;
        }
        else {
            $totalLevels[$level]++;
        }
    }
    uasort($totalLevels, function($a, $b) {
        if ($a == $b) {
            return 0;
        }
        return ($a < $b) ? 1 : -1;
    });
    return $totalLevels;
}

function findInvalidLevels($specified, $present) {
    $diff = array_diff($specified, $present);
    return sizeof($diff) > 0 ? $diff : false;
}