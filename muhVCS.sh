#!/usr/bin/env sh

source header.sh
checkInstallPackage rsync bat

#TODO option [list] with empty repository gives out an error - FIX
#TODO Make 4th directory in which it is going to dump rolled back version of the stuff instead of project directory

if ! (return 2>/dev/null); then
    function __init__ {
        readonly diffStorageDirName="diffStorage (DO NOT TOUCH)"
        readonly endNodeDirName="endNode (DO NOT TOUCH)"
        readonly projectDirName="project (work here)"
        if [[ $(basename "$(pwd)") == "$diffStorageDirName" ]] ||
               [[ $(basename "$(pwd)") == "$endNodeDirName" ]] ||
               [[ $(basename "$(pwd)") == "$projectDirName" ]]; then
            readonly mainDirectory="$(realpath ..)"
        elif [[ "$(pwd)" == *"$projectDirName"* ]]; then
            local temp="$(pwd)"
            readonly mainDirectory="${temp%$projectDirName*}"
        else
            readonly mainDirectory="$(realpath .)"
        fi
        readonly diffStorageDir="$mainDirectory/$diffStorageDirName"
        readonly endNodeDir="$mainDirectory/$endNodeDirName"
        readonly projectDir="$mainDirectory/$projectDirName"
        readonly ignoreFile="$mainDirectory/.vcsIgnore"

        readonly endNodeDirNameForSaving="./$endNodeDirName"
        readonly projectDirNameForSaving="./$projectDirName"
        
        diffStorageDirEmpty=1
        endNodeDirEmpty=1
        projectDirEmpty=1
        currentVersionFilePath=""
        currentVersionNumber=0
        oldestVersionFilePath=""
        oldestVersionNumber=0
    }
    function __args__ {
        local i=1
        for ((; i<($#+1); i++)); do
            local arg="${!i}"
            if [[ "$arg" == "init" ]]; then
                echo "$i init"
                return 0
            elif [[ "$arg" == "save" ]]; then
                echo "$i save"
                return 0
            elif [[ "$arg" == "list" ]]; then
                echo "$i list"
                return 0
            elif [[ "$arg" == "show" ]]; then
                echo "$i show"
                return 0
            elif [[ "$arg" == "current" ]] || [[ "$arg" == "cur" ]]; then
                echo "$i current"
                return 0
            elif [[ "$arg" == "rollback" ]] || [[ "$arg" == "rb" ]]; then
                echo "$i rollback"
                return 0
            elif [[ "$arg" == "cleanbottom" ]] || [[ "$arg" == "cb" ]]; then
                echo "$i cleanbottom"
                return 0
            elif [[ "$arg" == "cleantop" ]] || [[ "$arg" == "ct" ]]; then
                echo "$i cleantop"
                return 0
            elif [[ "$arg" == "cleanall" ]]; then
                echo "$i cleanall"
                return 0
            elif [[ "$arg" == "--help" ]] || [[ "$arg" == "-h" ]]; then
                echo "$i --help"
                return 0
            fi
        done
        failCond "true" "Wrong options. See --help for help."
    }
    function getLatestDiff {
        local dirPath="$1"
        local temp=$(find "$dirPath" -type f -name "*.diff" | sort -r | head -n 1)
        echo $temp
    }
    function getOldestDiff {
        local dirPath="$1"
        local temp=$(find "$dirPath" -type f -name "*.diff" | sort | head -n 1)
        echo $temp
    }
    function getDiffVersion {
        local versionNumber="$1"
        if [ "${versionNumber:(-5)}" == ".diff" ]; then
            local temp=$(basename "$versionNumber" ".diff")
            temp=${temp:5}
            echo $temp
        fi
    }
    function isValidVersionNumber {
        local versionNumber="$1"
        if [[ "$versionNumber" =~ ^[0-9]+$ ]] && [ $versionNumber -ge $oldestVersionNumber ] && \
               [ $currentVersionNumber -ge $versionNumber ]; then
            echo 1
        else
            echo 0
        fi
    }
    function handleGivenVersionNumber {
        local versionNumber="$1"
        if [ ! $(isValidVersionNumber "$versionNumber") -eq 1 ]; then
            echo "File version was not found."
            exit 0
        fi
    }
    function printCommentPrintPatch {
        local versionNumber="$1"
        printf "Contents of the patch$versionNumber:\n"
        batcat "$diffStorageDir/patch$versionNumber.diff"    
        printf "\nComment for the patch$versionNumber:\n"
        batcat "$diffStorageDir/comment$versionNumber.txt"
    }
    function restoreCurState {
        rsync -r --delete "$endNodeDir/" "$projectDir/"
    }
    function updateEndNode {
        rsync -r --delete "$projectDir/" "$endNodeDir/"
    }
    function doRollback {
        local givenVersionNumber="$1"
        restoreCurState
        local i=$currentVersionNumber
        for ((; i>=$givenVersionNumber; i--)); do
            patch --directory="$mainDirectory" -p1 < "$diffStorageDir/patch$i.diff"
        done
        #echo "Printing contents of the rollback patch."
        #printCommentPrintPatch "$givenVersionNumber"
    }
    function constructDiffCommand {
        local pathsave="$(pwd)"
        cd "$mainDirectory"
        local temp="diff -ruaN"
        while read -r line; do
            temp+=" -x '$line'"
        done <"$ignoreFile"
        temp+=" '$projectDirNameForSaving/' '$endNodeDirNameForSaving/'"
        echo "$temp"
        cd "$pathsave"
    }
    function evalConstutedDiff {
        local pathsave="$(pwd)"
        cd "$mainDirectory"
        echo "$(eval $(constructDiffCommand))"
        cd "$pathsave"
    }
    function deleteDiffRange {
        local i=$1
        local upToRange=$2
        for ((; i<$upToRange; i++)); do
            rm "$diffStorageDir/patch$i.diff"
            rm "$diffStorageDir/comment$i.txt"
        done
    }
    function moveInitFilesToProjectDir {
        mkdirSilently "$projectDir/"
        ls -a "$mainDirectory/" | while read line; do
            if [ "$mainDirectory/$line" != "$projectDir" ] && \
                   [ "$line" != "." ] && \
                   [ "$line" != ".." ]; then
                mv "$mainDirectory/$line" "$projectDir/$line"
            fi
        done
    }
    function moveProjectFilesToMainDir {
        ls -a "$projectDir/" | while read line; do
            if [ "$line" != "." ] && \
                   [ "$line" != ".." ]; then
                mv "$projectDir/$line" "$mainDirectory/$line"
            fi
        done
    }
    function saveVersion {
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
            if [ "$(evalConstutedDiff)" == "" ]; then
                echo "No changes spotted! Patch is not created, exitting..."
                exit 0
            else
                echo "Saving the node, creating the patch."
                ((currentVersionNumber++))
                echo "Please provide a comment on the changes: (To quit enter the :q line input)"
                echo "" > "$diffStorageDir/comment$currentVersionNumber.txt"
                while read -r line; do
                    if [[ $line == ":q" ]]; then
                        break;
                    fi
                    echo "$line" >> "$diffStorageDir/comment$currentVersionNumber.txt"
                done
                evalConstutedDiff > "$diffStorageDir/patch$currentVersionNumber.diff"
                updateEndNode
            fi
        fi
    }
    function scanState {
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
    function initialize {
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
    function printListPatches {
        echo "Patches present:"
        local i=$oldestVersionNumber
        for ((; i<=$currentVersionNumber; i++)); do
            printf "patch$i: \n"
            batcat "$diffStorageDir/comment$i.txt"
            printf "\n"
        done
    }
    function constructCbMsg {
        local versionNumber="$1"
        local msg="You are about to delete versions: \n"
        local i=$oldestVersionNumber
        for ((; i < $versionNumber; i++)); do
            msg+="$i  "
        done
        msg+="\n"
        echo $msg
    }
    function constructCtMsg {
        local versionNumber="$1"
        local msg="You are about to delete versions: \n"
        local i=$currentVersionNumber
        for ((; i > $versionNumber; i--)); do
            msg+="$i  "
        done
        msg+="\n"
        echo $msg
    }
    function printHelpOptions {
        printf "\nOptions:"
        printf "\n\tinit \t Initializes environment for work at ./ directory.\n"
        printf "\n\tsave \t Saves the progress. (Please mention ignore files in the ignore file in diff -x argument format)\n"
        printf "\n\tlist \t Lists all nodes available to do a rollback.\n"
        printf "\n\tshow [Patch number] \t Shows comment and contents of a given patch number.\n"
        printf "\n\trollback/rb [Patch number] \t Loads the state of the project to a specific node.\n"
        printf "\n\tcurrent/cur \t Restores the current state (node).\n"
        printf "\n\tcleanbottom/cb [Patch number] \t Deletes saves from the bottom to a given patch number.\n"
        printf "\n\tcleantop/ct [Patch number] \t Deletes saves from the top to a given patch number and rollbacks \
to the given node.\n"
        printf "\n\tcleanall \t Deletes initialization and all saves. Leaves only the latest node.\n"
        printf "\n\t--help/-h \t Prints this message\n"
        printf "\n"
    }
    function __main__ {
        __init__
        local argsAns=$(__args__ "$@")
        local optionArgIndex="$(echo "$argsAns" | grep -o '^[^ ]*' | tr -d ' ')"
        local optionArgName="$(echo "$argsAns" | grep -o ' .*' | tr -d ' ')"
        case "$optionArgName" in
            "init")
                initialize
                ;;
            "save")
                scanState
                saveVersion
                ;;
            "list")
                scanState
                printListPatches
                ;;
            "show")
                scanState
                local nextArgIndex=$(($optionArgIndex+1))
                local versionNumber="${!nextArgIndex}"
                echo $
                handleGivenVersionNumber "$versionNumber"
                printCommentPrintPatch "$versionNumber"
                ;;
            "current")
                scanState
                restoreCurState
                echo "Restored the state to the latest version."
                ;;
            "rollback")
                scanState
                local nextArgIndex=$(($optionArgIndex+1))
                local versionNumber="${!nextArgIndex}"
                handleGivenVersionNumber "$versionNumber"
                # TODO Bug: when you are rolling back from already rollbacked state it always offers to save the state
                # which might cause problems
                if [ ! "$(evalConstutedDiff)" == "" ]; then
                    askEvalDialogue "Would you like to save your work?" "saveVersion"
                fi
                doRollback "$versionNumber"
                ;;
            "cleanbottom")
                scanState
                local nextArgIndex=$(($optionArgIndex+1))
                local versionNumber="${!nextArgIndex}"
                handleGivenVersionNumber "$versionNumber"
                askEvalDialogue "$(constructCbMsg "$versionNumber")" "deleteDiffRange $oldestVersionNumber $versionNumber"
                ;;
            "cleantop")
                scanState
                local nextArgIndex=$(($optionArgIndex+1))
                local versionNumber="${!nextArgIndex}"
                handleGivenVersionNumber "$versionNumber"
                askEvalDialogue "$(constructCtMsg "$versionNumber")" "doRollback '$versionNumber'; \
deleteDiffRange $((temp+1)) $((currentVersionNumber+1)); updateEndNode;"
                ;;
            "cleanall")
                scanState
                askEvalDialogue "You are about to delete all version control associated files \
beside the contents of project folder! Proceed?" \
                                "rm -r '$diffStorageDir' '$endNodeDir' '$ignoreFile';\
moveProjectFilesToMainDir; rm -r '$projectDir'"
                ;;
            "--help")
                printHelpOptions
                ;;
        esac
    }    
    __main__ "$@"
fi
#TODO TEST THE SHIT OUT OF THE DEMO
#TODO Include support for branching
#     TODO Read whats the logic behind branching in terms of diff files and merge conflicts
#TODO Include option to edit comments
