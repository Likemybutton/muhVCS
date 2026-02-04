#!/usr/bin/env sh
source header.sh
checkInstallPackage rsync
readonly diffStorageDirName="diffStorage (DO NOT TOUCH)"
readonly endNodeDirName="endNode (DO NOT TOUCH)"
readonly projectDirName="project (work here)"
if [[ $(basename "$(pwd)") == "$diffStorageDirName" ]] ||
       [[ $(basename "$(pwd)") == "$endNodeDirName" ]] ||
       [[ $(basename "$(pwd)") == "$projectDirName" ]]; then
    readonly mainDirectory=".."
elif [[ "$(pwd)" == *"$projectDirName"* ]]; then
    temp="$(pwd)"
    readonly mainDirectory="${temp%$projectDirName*}"
    unset temp
else
    readonly mainDirectory="."
fi
readonly diffStorageDir="$mainDirectory/$diffStorageDirName"
readonly endNodeDir="$mainDirectory/$endNodeDirName"
readonly projectDir="$mainDirectory/$projectDirName"
readonly ignoreFile="$mainDirectory/.vcsIgnore"
diffStorageDirEmpty=1
endNodeDirEmpty=1
projectDirEmpty=1
currentVersionFilePath=""
currentVersionNumber=0
oldestVersionFilePath=""
oldestVersionNumber=0 
function getLatestDiff() {
    local temp=$(find "$1" -type f -name "*.diff" | sort -r | head -n 1)
    echo $temp
}
function getOldestDiff() {
    local temp=$(find "$1" -type f -name "*.diff" | sort | head -n 1)
    echo $temp
}
function getDiffVersion() {
    local arg="$1"
    if [ "${arg:(-5)}" == ".diff" ]; then
        local temp=$(basename "$1" ".diff")
        temp=${temp:5}
        echo $temp
    fi
}
function isValidVersionNumber() {
    if [[ "$1" =~ ^[0-9]+$ ]] && [ $1 -ge $oldestVersionNumber ] && \
           [ $currentVersionNumber -ge $1 ]; then
        echo 1
    else
        echo 0
    fi
}
function handleGivenVersionNumber() {
    if [ ! $(isValidVersionNumber "$1") -eq 1 ]; then
        echo "File version was not found."
        exit 0
    fi
}
function printCommentPrintPatch() {
    printf "Contents of the patch$1:\n"
    cat "$diffStorageDir/patch$1.diff"    
    printf "\nComment for the patch$1:\n"
    cat "$diffStorageDir/comment$1.txt"
}
function restoreCurState() {
    rsync -r --delete "$endNodeDir/" "$projectDir/"
}
function updateEndNode() {
    rsync -r --delete "$projectDir/" "$endNodeDir/"
}
function doRollback() {
    restoreCurState
    local i=$currentVersionNumber
    for ((; i>=$1; i--)); do
        patch --directory="$mainDirectory" -p1 < "$diffStorageDir/patch$i.diff"
    done
    echo "Printing contents of the rollback patch."
    printCommentPrintPatch "$1"
}
function constructDiffCommand() {
    local temp="diff -ruaN"
    while read -r line; do
        temp+=" -x '$line'"
    done <"$ignoreFile"
    temp+=" '$projectDir/' '$endNodeDir/'"
    echo "$temp"
}
function deleteDiffRange() {
    local i=$1
    for ((; i<$2; i++)); do
        rm "$diffStorageDir/patch$i.diff"
        rm "$diffStorageDir/comment$i.txt"
    done
}
function moveInitFilesToProjectDir() {
    mkdirSilently "$projectDir/"
    ls -a "$mainDirectory/" | while read line; do
        if [ "$mainDirectory/$line" != "$projectDir" ] && \
           [ "$line" != "." ] && \
           [ "$line" != ".." ]; then
            mv "$mainDirectory/$line" "$projectDir/$line"
        fi
    done
}
function moveProjectFilesToMainDir() {
    ls -a "$projectDir/" | while read line; do
        if [ "$line" != "." ] && \
           [ "$line" != ".." ]; then
            mv "$projectDir/$line" "$mainDirectory/$line"
        fi
    done
}
function saveVersion() {
    if [ $projectDirEmpty -eq 1 ]; then
        echo "No files in the project directory. Nothing to save, exiting..."
        exit 0
    elif [ $diffStorageDirEmpty -eq 0 ] && [ $endNodeDirEmpty -eq 1 ]; then
        echo "I TOLD YOU NOT TO TOUCH THE END NODE DIRECTORY. Good luck restoring the correct last node now fool."
        echo "Clear out the diffStorage and start over."
        exit 0
    elif [ $diffStorageDirEmpty -eq 1 ] && [ $endNodeDirEmpty -eq 1 ]; then
        echo "Copying the project to the reserve."
        updateEndNode
    else
        if [ "$(eval $(constructDiffCommand))" == "" ]; then
            echo "No changes spotted! Patch is not created, exitting..."
            exit 0
        else
            echo "Saving the node, creating the patch."
            ((currentVersionNumber++))
            #TODO Make a cli interface to support multi-line input
            echo "Please provide a comment on the changes:"
            read comm
            echo "$comm" > "$diffStorageDir/comment$currentVersionNumber.txt"
            eval "$(constructDiffCommand) > '$diffStorageDir/patch$currentVersionNumber.diff'"
            updateEndNode
        fi
    fi
}
function scanState() {
    if [ ! -d "$diffStorageDir/" ] || [ ! -d "$endNodeDir/" ] || \
           [ ! -d "$projectDir/" ] || [ ! -f "$ignoreFile" ]; then
        echo "Application is not detecting the full set of core directories and the ignore file. Init first please!"
        exit 0
    fi
    if [ "$(checkEmptyFolder "$diffStorageDir/")" == "Not empty" ]; then
        diffStorageDirEmpty=0
        currentVersionFilePath=$(getLatestDiff "$diffStorageDir")
        currentVersionNumber=$(getDiffVersion "$currentVersionFilePath")
        oldestVersionFilePath=$(getOldestDiff "$diffStorageDir")
        oldestVersionNumber=$(getDiffVersion "$oldestVersionFilePath")
        local i=$oldestVersionNumber
        for ((; i<=$currentVersionNumber; i++)); do
            if [ ! -f "$diffStorageDir/patch$i.diff" ]; then
                echo "Patches are not sequential, continuity broken! Please fix!"
                exit 0
            fi
        done
    fi
    if [ "$(checkEmptyFolder "$endNodeDir/")" == "Not empty" ]; then
        endNodeDirEmpty=0
    fi
    if [ "$(checkEmptyFolder "$projectDir/")" == "Not empty" ]; then
        projectDirEmpty=0
    fi
}
function initialize() {
    if [ ! -d "$diffStorageDir/" ] && [ ! -d "$endNodeDir/" ] && \
           [ ! -d "$projectDir/" ] && [ ! -f "$ignoreFile" ] && \
           [ "$(checkEmptyFolder "$mainDirectory/")" == "Not empty" ]; then
        echo "Initializing the working environment."
        askEvalDialogue "Application is not detecting core directories.\nProject \
files are detected in the main directory.\nMove them to project directory and initialize here?" \
                        "moveInitFilesToProjectDir; mkdirSilently '$diffStorageDir/'; \
mkdirSilently '$endNodeDir/'; touch '$ignoreFile'"
        scanState
        saveVersion
    elif [ "$(checkEmptyFolder "$mainDirectory/")" == "Empty" ]; then
        echo "Initializing the working environment."
        askEvalDialogue "Application is not detecting core directories. Initialize here?" \
                        "mkdirSilently '$diffStorageDir/'; mkdirSilently '$endNodeDir/'; \
mkdirSilently '$projectDir/'; touch '$ignoreFile'"
        scanState
        saveVersion
    elif [ ! -d "$diffStorageDir/" ] || [ ! -d "$endNodeDir/" ] || \
             [ ! -d "$projectDir/" ] || [ ! -f "$ignoreFile" ]; then
        echo "Initializing the working environment."
        askEvalDialogue "Application is not detecting whole set of core directories. Create?" \
                        "mkdirSilently '$diffStorageDir/'; mkdirSilently '$endNodeDir/'; \
touch '$ignoreFile'"
    fi
}
function printListPatches() {
    echo "Patches present:"
    local i=$oldestVersionNumber
    for ((; i<=$currentVersionNumber; i++)); do
        printf "patch$i: "
        cat "$diffStorageDir/comment$i.txt"
        printf "\n"
    done
}
function constructCbMsg() {
    local msg="You are about to delete versions: \n"
    local i=$oldestVersionNumber
    for ((; i<$2; i++)); do
        msg+="$i  "
    done
    msg+="\n"
    echo $msg
}
function constructCtMsg() {
    local msg="You are about to delete versions: \n"
    local i=$currentVersionNumber
    for ((; i>$2; i--)); do
        msg+="$i  "
    done
    msg+="\n"
    echo $msg
}
function printHelpOptions() {
    printf "\nOptions:"
    printf "\n\tinit \t Initializes environment for work at ./ directory.\n"
    printf "\n\tsave \t Saves the progress. (Please mention binary files into the ignore file)\n"
    printf "\n\tlist \t Lists all nodes available to do a rollback.\n"
    printf "\n\tshow [Patch number] \t Shows comment and contents of a given patch number.\n"
    printf "\n\trollback/rb [Patch number] \t Loads the state of the project to a specific node.\n"
    printf "\n\tcurrent/cur \t Restores the current state (node).\n"
    printf "\n\tcleanbottom/cb [Patch number] \t Deletes saves from the bottom to a given patch number.\n"
    printf "\n\tcleantop/ct [Patch number] \t Deletes saves from the top to a given patch number and rollbacks \
to the given node.\n"
    printf "\n\tcleanall \t Deletes initialization and all saves. Leaves only the latest node.\n"
    printf "\n\t--help \t Prints this message\n"
    printf "\n"
}
function main() {
    if [ "$1" == "init" ]; then
        initialize
    elif [ "$1" == "save" ]; then
        scanState
        saveVersion
    elif [ "$1" == "list" ]; then
        scanState
        printListPatches
    elif [ "$1" == "show" ]; then
        scanState
        handleGivenVersionNumber "$2"
        printCommentPrintPatch "$2"
    elif [ "$1" == "current" ] || [ "$1" == "cur" ]; then
        scanState
        restoreCurState
        echo "Restored the state to the latest version."
    elif [ "$1" == "rollback" ] || [ "$1" == "rb" ]; then
        scanState
        handleGivenVersionNumber "$2"
        if [ ! "$(eval $(constructDiffCommand))" == "" ]; then
            askEvalDialogue "Would you like to save your work?" "saveVersion"
        fi
        doRollback "$2"
    elif [ "$1" == "cleanbottom" ] || [ "$1" == "cb" ]; then
        scanState
        handleGivenVersionNumber "$2"
        askEvalDialogue "$(constructCbMsg)" "deleteDiffRange $oldestVersionNumber $2"
    elif [ "$1" == "cleantop" ] || [ "$1" == "ct" ]; then
        scanState
        handleGivenVersionNumber "$2"
        askEvalDialogue "$(constructCtMsg)" "doRollback '$2'; deleteDiffRange $((temp+1)) \
$((currentVersionNumber+1)); updateEndNode;"
    elif [ "$1" == "cleanall" ]; then
        scanState
        askEvalDialogue "You are about to delete all version control associated files \
beside the contents of project folder! Proceed?" \
                        "rm -r '$diffStorageDir' '$endNodeDir' '$ignoreFile';\
moveProjectFilesToMainDir; rm -r '$projectDir'"
    elif [ "$1" == "--help" ] || [ "$1" == "-h" ]; then
        printHelpOptions
    else
        echo "Wrong options. See --help for help."
    fi
}
main "$@"

#TODO TEST THE SHIT OUT OF THE DEMO
#TODO Include support for branching
