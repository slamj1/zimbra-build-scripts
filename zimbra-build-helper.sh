#!/bin/bash
#
##############################
# Zimbra Build Helper Script #
# Prepared By: Ian Walker    #
# Version: 1.3.0             #
#                            #
# Supports:                  #
#     AlmaLinux 8/9          #
#     Oracle Linux 8         #
#     RHEL 8/9               #
#     Rocky Linux 8/9        #
#     Ubuntu 22.04/24.04     #
##############################

#############
# Variables #
#############
MAINDIR=/home/git
PROJECTDIR=zimbra

# ------------------------------------------------------------------------------
# Release-tag enforcement (fail-closed):
# A build may ONLY proceed from a release tag (X.Y.Z, e.g. 10.1.21) that is
# actually published by the upstream Zimbra project on GitHub. The tag must be
# set as BUILD_TAG in config.build and must exist on every repo in GATE_REPOS
# under ZIMBRA_GIT_ORG, otherwise --build-zimbra refuses to start.
# GATE_REPOS: zm-build drives the build; zm-mailbox is the primary module repo
# whose tag proves the per-module tagged release set was published.
# ------------------------------------------------------------------------------
GATE_REPOS="zm-build zm-mailbox"
ZIMBRA_GIT_ORG="https://github.com/Zimbra"

#########################################
# DON"T EDIT ANYTHING BELOW THESE LINES #
#########################################

# Supported distros variable
DISTROS="AlmaLinux 8/9, Oracle Linux 8, RHEL 8/9, Rocky Linux 8/9, Ubuntu 22.04/24.04"

#############
# Functions #
#############

install_dependencies() {
    # Get DISTRIB_ID, install lsb_release package if necessary
    if [ -f "/usr/bin/lsb_release" ]
    then
        DISTRIB_ID=`lsb_release -i | awk '{print $3}'`
    else
        if [ -f "/etc/redhat-release" ]
        then
            EL_VER=`grep VERSION_ID /etc/os-release | cut -f2 -d "=" | sed 's/"//g'`
            if [[ "${EL_VER}" == "9"* ]]
            then
                sudo dnf install -y https://dl.fedoraproject.org/pub/epel/epel-release-latest-9.noarch.rpm
                sudo dnf install -y lsb_release
            else
                sudo yum install -y redhat-lsb
            fi
        else
            sudo apt-get install -y lsb-release
        fi
        DISTRIB_ID=`lsb_release -i | awk '{print $3}'`
    fi

    # Start installing dependencies
    if [ "${DISTRIB_ID}" == "Ubuntu" ]
    then
        # Get release information
        DISTRIB_RELEASE=`lsb_release -r | awk '{print $2}'`

        # Check if running supported version and install dependencies or inform user of unsupported version and exit
        if [ "${DISTRIB_RELEASE}" == "22.04" ] || [ "${DISTRIB_RELEASE}" == "24.04" ]
        then
            deb_pkg_install
        else
            echo "You are running an unsupported Ubuntu release!"
            exit 1
        fi
    elif [ "${DISTRIB_ID}" == "OracleServer" ] || [ "${DISTRIB_ID}" == "RedHatEnterpriseServer" ] || [ "${DISTRIB_ID}" == "RedHatEnterprise" ] || [ "${DISTRIB_ID}" == "Rocky" ] || [ "${DISTRIB_ID}" == "RockyLinux" ] || [ "${DISTRIB_ID}" == "AlmaLinux" ]
    then
        # Get release information
        DISTRIB_RELEASE=`lsb_release -r | awk '{print $2}' | cut -f1 -d "."`

        # Check if running supported version and install dependencies or inform user of unsupported version and exit
        if [ "${DISTRIB_RELEASE}" == "8" ] && [[ "${DISTRIB_ID}" == "RedHatEnterprise" || "${DISTRIB_ID}" == "Rocky" || "${DISTRIB_ID}" == "AlmaLinux" ]]
        then
            el8_pkg_install
            is_ant_excluded
        elif [ "${DISTRIB_RELEASE}" == "9" ] && [[ "${DISTRIB_ID}" == "RedHatEnterprise" || "${DISTRIB_ID}" == "RockyLinux" || "${DISTRIB_ID}" == "AlmaLinux" ]]
        then
            el9_pkg_install
        # Check if running Oracle Linux
        elif [ "${DISTRIB_RELEASE}" == "8" ] && [ "${DISTRIB_ID}" == "OracleServer" ]
        then
            oel8_pkg_install
        else
            echo "You are running an unsupported AlmaLinux/Oracle/RHEL/Rocky release!"
            exit 1
        fi
    else
        echo "Unsupported distribution!"
        echo "This script only supports: ${DISTROS}"
        exit 1
    fi
}

# Installs dependencies for Ubuntu
deb_pkg_install() {
    sudo apt-get install -y software-properties-common openjdk-8-jdk ant ant-optional ant-contrib dos2unix ruby git maven build-essential rsync wget debhelper
    sudo apt-get remove --purge -y openjdk-11-jre-headless
}

# Installs dependencies for EL8
el8_pkg_install() {
    if [ "${DISTRIB_RELEASE}" == "8" ] && [ "${DISTRIB_ID}" == "RedHatEnterprise" ]
    then
        sudo subscription-manager repos --enable codeready-builder-for-rhel-8-x86_64-rpms
    else
        sudo dnf install -y dnf-plugins-core
        sudo dnf config-manager --set-enabled powertools
    fi
    sudo dnf group install -y "Development Tools"
    sudo dnf module enable -y javapackages-tools
    sudo dnf install -y java-1.8.0-openjdk gcc-c++ ant-junit dos2unix ruby git maven cpan wget rpm-build createrepo rsync
}

# Installs dependencies for EL9
el9_pkg_install() {
    if [ "${DISTRIB_RELEASE}" == "9" ] && [ "${DISTRIB_ID}" == "RedHatEnterprise" ]
    then
        sudo subscription-manager repos --enable codeready-builder-for-rhel-9-x86_64-rpms
    else
        sudo dnf install -y dnf-plugins-core
        sudo dnf config-manager --set-enabled crb
    fi
    sudo dnf group install -y "Development Tools"
    sudo dnf install -y javapackages-tools
    sudo dnf install -y java-1.8.0-openjdk gcc-c++ ant-junit dos2unix ruby git maven-openjdk8 cpan wget rpm-build createrepo rsync
    sudo dnf remove -y java-11-openjdk java-11-openjdk-devel
    sudo dnf remove -y java-17-openjdk java-17-openjdk-devel
}

# Installs dependencies for OEL8
oel8_pkg_install() {
    sudo dnf group install -y "Development Tools"
    sudo dnf config-manager --set-enabled ol8_codeready_builder
    sudo dnf module enable -y javapackages-tools
    sudo dnf install -y java-1.8.0-openjdk java-1.8.0-openjdk-devel
    sudo dnf install -y gcc-c++ ant-junit dos2unix ruby git maven cpan wget rpm-build createrepo rsync
}

# Fixes ant ant-lib dependency problem between packages and modules
is_ant_excluded() {
    IS_ANT_EXCLUDE=`grep -c "exclude=ant ant-lib" /etc/dnf/dnf.conf`
    if [ ${IS_ANT_EXCLUDE} = 0 ]
    then
        sudo echo "exclude=ant ant-lib" >> /etc/dnf/dnf.conf
    fi
}

# rc 0 only when refs/tags/<$2> exists on <$1> in the upstream Zimbra org
repo_tag_exists() {
    [ -n "$(git ls-remote --exit-code --tags "${ZIMBRA_GIT_ORG}/$1.git" "refs/tags/$2" 2>/dev/null)" ]
}

# Fail-closed gate: config.build must carry BUILD_TAG = X.Y.Z matching
# BUILD_RELEASE_NO, and that tag must be published upstream in every GATE_REPO.
# Sets global BUILD_TAG for downstream clones on success.
validate_release_tag() {
    BUILD_TAG=`grep -E '^BUILD_TAG *=' config.build | head -1 | awk -F= '{gsub(/[ \t\r]/,"",$2); print $2}'`

    if [ -z "${BUILD_TAG}" ]; then
        echo -e "${RED}ERROR: BUILD_TAG is not set in config.build.${NORMAL}"
        echo "Builds are only allowed from a release tag published by upstream Zimbra."
        echo "Add a line such as: BUILD_TAG = 10.1.21"
        echo "Tags live at ${ZIMBRA_GIT_ORG}/zm-build/tags"
        return 1
    fi

    if ! [[ "${BUILD_TAG}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo -e "${RED}ERROR: BUILD_TAG '${BUILD_TAG}' is not a valid Zimbra release tag (expected X.Y.Z).${NORMAL}"
        return 1
    fi

    BUILD_RELEASE_NO_CFG=`grep -E '^BUILD_RELEASE_NO *=' config.build | head -1 | awk -F= '{gsub(/[ \t\r]/,"",$2); print $2}'`
    if [ "${BUILD_RELEASE_NO_CFG}" != "${BUILD_TAG}" ]; then
        echo -e "${RED}ERROR: config.build BUILD_RELEASE_NO (${BUILD_RELEASE_NO_CFG}) does not match BUILD_TAG (${BUILD_TAG}).${NORMAL}"
        echo "Both must name the same upstream release tag."
        return 1
    fi

    echo "Validating release tag ${BUILD_TAG} against ${ZIMBRA_GIT_ORG} ..."
    MISSING=""
    for REPO in ${GATE_REPOS}; do
        if repo_tag_exists "${REPO}" "${BUILD_TAG}"; then
            echo "  [OK]      ${REPO}:${BUILD_TAG}"
        else
            echo -e "  ${RED}[MISSING]${NORMAL} ${REPO}: tag ${BUILD_TAG} not found"
            MISSING="${MISSING} ${REPO}"
        fi
    done
    if [ -n "${MISSING}" ]; then
        echo -e "${RED}ERROR: release tag ${BUILD_TAG} is not published upstream in:${MISSING}${NORMAL}"
        echo "Refusing to build. Choose a tag listed at ${ZIMBRA_GIT_ORG}/zm-build/tags"
        echo "(upstream publishes the tag once the release is complete - before that"
        echo " there is no verified source containing its fixes)."
        return 1
    fi
    echo "Release tag ${BUILD_TAG} validated against upstream."
    return 0
}

# ------------------------------------------------------------------------------
# Per-repo ref resolution (fail-closed), run inside the tag-pinned zm-build
# clone against the manifest build.pl itself uses
# (instructions/FOSS_repo_list.pl -> the same 54 module repos).
#
# Upstream Zimbra releases are TAGS, not branches, and the frozen third-party
# forks in the manifest (ical4j-0.9.16-patched, ant-*-patched, ...) are only
# tagged per major release (e.g. 10.1.0) - a 10.1.21 branch/tag simply does
# not exist on them. So --git-default-branch=<tag> cannot work. Instead every
# repo is resolved explicitly and pinned via build.pl --git-overrides:
#
#   1. manifest declares tag/branch/remote -> build.pl uses it (upstream intent)
#   2. refs/tags/<BUILD_TAG> exists          -> pin tag <BUILD_TAG>
#   3. refs/heads/release/<BUILD_TAG> exists -> pin branch release/<BUILD_TAG>
#   4. refs/heads/<BUILD_TAG> exists         -> pin branch <BUILD_TAG>
#   5. newest published X.Y.Z(-GA) tag       -> pin that tag (loud warning;
#      frozen forks are unchanged between majors; this pins a real published
#      commit instead of a moving branch tip)
#   6. none of the above                     -> build ABORTS (no develop/
#      master fallback, ever)
#
# Every resolution (repo, ref, commit SHA) is written to a per-build source
# manifest under ${MAINDIR}/${PROJECTDIR} for audit/reproducibility.
# ------------------------------------------------------------------------------
resolve_repo_refs() {
    REPO_LIST="instructions/FOSS_repo_list.pl"
    if [ ! -f "${REPO_LIST}" ]; then
        echo -e "${RED}ERROR: ${REPO_LIST} not found (must run inside the tag-pinned zm-build clone).${NORMAL}"
        return 1
    fi

    GIT_OVERRIDE_ARGS=()
    UNRESOLVED=""
    BUILD_MANIFEST="${MAINDIR}/${PROJECTDIR}/build-manifest-${BUILD_TAG}.txt"
    : > "${BUILD_MANIFEST}"

    echo "Resolving module repo refs for release ${BUILD_TAG} (fail-closed) ..."
    while IFS= read -r line; do
        repo=`echo "${line}" | sed -nE 's/.*name[[:space:]]*=>[[:space:]]*"([^"]+)".*/\1/p'`
        [ -z "${repo}" ] && continue
        mtag=`echo "${line}" | sed -nE 's/.*tag[[:space:]]*=>[[:space:]]*"([^"]+)".*/\1/p'`
        mbranch=`echo "${line}" | sed -nE 's/.*branch[[:space:]]*=>[[:space:]]*"([^"]+)".*/\1/p'`
        mremote=`echo "${line}" | sed -nE 's/.*remote[[:space:]]*=>[[:space:]]*"([^"]+)".*/\1/p'`

        if [ -n "${mtag}" ] || [ -n "${mbranch}" ] || [ -n "${mremote}" ]; then
            echo "  [MANIFEST]  ${repo}: build.pl manifest pin (tag='${mtag}' branch='${mbranch}' remote='${mremote}')"
            printf '%-45s manifest\ttag=%s branch=%s remote=%s\n' "${repo}" "${mtag}" "${mbranch}" "${mremote}" >> "${BUILD_MANIFEST}"
            continue
        fi

        refs=`git ls-remote "${ZIMBRA_GIT_ORG}/${repo}.git" 2>/dev/null`
        if [ -z "${refs}" ]; then
            echo -e "  ${RED}[UNRESOLVED]${NORMAL} ${repo}: no refs reachable at ${ZIMBRA_GIT_ORG}/${repo}.git"
            UNRESOLVED="${UNRESOLVED} ${repo}"
            continue
        fi

        sha=`echo "${refs}" | awk -v r="refs/tags/${BUILD_TAG}" '$2 == r {print $1; exit}'`
        if [ -n "${sha}" ]; then
            GIT_OVERRIDE_ARGS+=(--git-overrides "${repo}.tag=${BUILD_TAG}")
            echo "  [TAG]       ${repo}:${BUILD_TAG}"
            printf '%-45s tag\t%s\t%s\n' "${repo}" "${BUILD_TAG}" "${sha}" >> "${BUILD_MANIFEST}"
            continue
        fi

        sha=`echo "${refs}" | awk -v r="refs/heads/release/${BUILD_TAG}" '$2 == r {print $1; exit}'`
        if [ -n "${sha}" ]; then
            GIT_OVERRIDE_ARGS+=(--git-overrides "${repo}.branch=release/${BUILD_TAG}")
            echo "  [BRANCH]    ${repo}:release/${BUILD_TAG}"
            printf '%-45s branch\trelease/%s\t%s\n' "${repo}" "${BUILD_TAG}" "${sha}" >> "${BUILD_MANIFEST}"
            continue
        fi

        sha=`echo "${refs}" | awk -v r="refs/heads/${BUILD_TAG}" '$2 == r {print $1; exit}'`
        if [ -n "${sha}" ]; then
            GIT_OVERRIDE_ARGS+=(--git-overrides "${repo}.branch=${BUILD_TAG}")
            echo "  [BRANCH]    ${repo}:${BUILD_TAG}"
            printf '%-45s branch\t%s\t%s\n' "${repo}" "${BUILD_TAG}" "${sha}" >> "${BUILD_MANIFEST}"
            continue
        fi

        last_tag=`echo "${refs}" | awk '/refs\/tags\// {sub("refs/tags/","",$2); print $2}' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+(-GA)?$' | sort -V | tail -1`
        if [ -n "${last_tag}" ]; then
            sha=`echo "${refs}" | awk -v r="refs/tags/${last_tag}" '$2 == r {print $1; exit}'`
            GIT_OVERRIDE_ARGS+=(--git-overrides "${repo}.tag=${last_tag}")
            echo -e "  ${YELLOW}[LAST TAG]  ${repo}: no ${BUILD_TAG}; pinned to last published tag ${last_tag}${NORMAL}"
            printf '%-45s tag(last)\t%s\t%s\n' "${repo}" "${last_tag}" "${sha}" >> "${BUILD_MANIFEST}"
            continue
        fi

        echo -e "  ${RED}[UNRESOLVED]${NORMAL} ${repo}: no release ref and no published X.Y.Z tag"
        UNRESOLVED="${UNRESOLVED} ${repo}"
    done < "${REPO_LIST}"

    if [ -n "${UNRESOLVED}" ]; then
        echo -e "${RED}ERROR: could not resolve a safe upstream ref for:${UNRESOLVED}${NORMAL}"
        echo "Refusing to build (no silent develop/master fallback)."
        return 1
    fi

    echo "Module repo refs resolved; source manifest written to ${BUILD_MANIFEST}"
    return 0
}

# Clone a (config-only) upstream repo pinned to BUILD_TAG when the repo carries
# the tag; otherwise clone its default branch with a loud warning.
clone_pinned_repo() {
    if repo_tag_exists "$1" "${BUILD_TAG}"; then
        git clone --branch "${BUILD_TAG}" "${ZIMBRA_GIT_ORG}/$1"
    else
        echo -e "${YELLOW}WARNING: ${ZIMBRA_GIT_ORG}/$1 has no tag ${BUILD_TAG}; cloning default branch (config-only repo).${NORMAL}"
        git clone "${ZIMBRA_GIT_ORG}/$1"
    fi
}

build_zimbra() {
    # Exit if no config.build file
    if [ ! -f config.build ]
    then
        echo -e "\n${RED}ERROR: No config.build file!\n"
        echo -e "${NORMAL}Depending on the version of Zimbra you wish to build, you will need to"
        echo -e "copy either config.build.9 or config.build.10 to config.build first.\n"
        echo -e "Eg: ${YELLOW}cp config.build.10 config.build${NORMAL}\n"
        echo -e "if you wish to build Zimbra 10.\n"
        exit 1
    fi

    # Enforce: build ONLY from a release tag published by upstream Zimbra on GitHub
    validate_release_tag || exit 1

    # Get current userid - we need this if using sudo to fix directory permissions
    USERID=`echo ${USER}`

    # Configure umask to ensure successful builds
    umask 0022

    # Check if ${MAINDIR} exists, if not create it and set permissions
    if [ -d "${MAINDIR}" ]
    then
        echo "${MAINDIR} directory exists, continuing..."
    else
        sudo mkdir ${MAINDIR}
        sudo chown ${USERID}:${USERID} ${MAINDIR}
    fi

    # Check if ${MAINDIR}/${PROJECTDIR} exists and remove existing build in preparation for new build
    # or if it doesn't exist, then create it and set permissions
    if [ -d "${MAINDIR}/${PROJECTDIR}" ]
    then
        echo "${PROJECTDIR} directory exists, cleaning up .staging content..."
        rm -rf ${MAINDIR}/${PROJECTDIR}/.staging
    else
        sudo mkdir ${MAINDIR}/${PROJECTDIR}
        sudo chown ${USERID}:${USERID} ${MAINDIR}/${PROJECTDIR}
    fi

    # Get current year and month number
    YEAR=`date '+%y'`
    MONTH=`date '+%m'`

    # Set quarter based on month number
    if [ ${MONTH} -ge 01 ] && [ ${MONTH} -le 03 ]
    then
        QUARTER=01
    elif [ ${MONTH} -ge 04 ] && [ ${MONTH} -le 06 ]
    then
        QUARTER=02
    elif [ ${MONTH} -ge 07 ] && [ ${MONTH} -le 09 ]
    then
        QUARTER=03
    elif [ ${MONTH} -ge 10 ] && [ ${MONTH} -le 12 ]
    then
        QUARTER=04
    fi

    # Concatenate quarter and year into BUILD_NO
    NEW_BUILD_NO=${QUARTER}${YEAR}

    # Update BUILD_NO in config.build file for Zimbra
    CURRENT_BUILD_NO=`grep BUILD_NO config.build | awk '{print $3}'`
    sed -i "s/${CURRENT_BUILD_NO}/${NEW_BUILD_NO}/" config.build

    # Start preparing for build
    cp config.build ${MAINDIR}/${PROJECTDIR}
    cp patches/zimbra-store.patch ${MAINDIR}/${PROJECTDIR}
    cp patches/zimbra-rocky.patch ${MAINDIR}/${PROJECTDIR}
    cp patches/zimbra-alma.patch ${MAINDIR}/${PROJECTDIR}
    cp patches/zimbra-repo.patch ${MAINDIR}/${PROJECTDIR}
    cp patches/zimbra-jetty.xml.production.patch ${MAINDIR}/${PROJECTDIR}
    cp patches/zimbra-nginx.conf.main.template.patch ${MAINDIR}/${PROJECTDIR}
    cp patches/zimbra-utilfunc.sh.patch ${MAINDIR}/${PROJECTDIR}
    cp patches/zimbra-aspell-httpd.conf.patch ${MAINDIR}/${PROJECTDIR}
    cp patches/zm-web-client-ZmInviteMsgView.patch ${MAINDIR}/${PROJECTDIR}
    cp patches/zm-web-client-ZmCallListView.patch ${MAINDIR}/${PROJECTDIR}
    cp patches/zm-web-client-ZmQuickReminderDialog.patch ${MAINDIR}/${PROJECTDIR}
    cp patches/zm-web-client-ZmReminderDialog.patch ${MAINDIR}/${PROJECTDIR}
    cd ${MAINDIR}/${PROJECTDIR}

    # Patch Zimbra 9 to remove onlyoffice and fix nginx config
    ZIMBRA_VER=`grep BUILD_RELEASE_NO config.build | awk '{print $3}'`
    if [ "${ZIMBRA_VER}" == "9.0.0" ]
    then
        clone_pinned_repo zm-jetty-conf
        clone_pinned_repo zm-nginx-conf
        patch -l ${MAINDIR}/${PROJECTDIR}/zm-jetty-conf/conf/jetty/jetty.xml.production zimbra-jetty.xml.production.patch
        patch -l ${MAINDIR}/${PROJECTDIR}/zm-nginx-conf/conf/nginx/nginx.conf.main.template zimbra-nginx.conf.main.template.patch
    fi

    # Patch Zimbra to remove libphp.so from zm-aspell/conf/httpd.conf for Zimbra 9.0.0 and Zimbra 10.0.x versions
    # as they do not include PHP.
    #if [ "${ZIMBRA_VER}" == "9.0.0" ] || [[ "${ZIMBRA_VER}" == "10.0"* ]]
    #then
    #    git clone https://github.com/zimbra/zm-aspell
    #    patch -l ${MAINDIR}/${PROJECTDIR}/zm-aspell/conf/httpd.conf zimbra-aspell-httpd.conf.patch
    #fi

    # Clone zm-build repository pinned to the validated upstream release tag
    git clone --branch "${BUILD_TAG}" ${ZIMBRA_GIT_ORG}/zm-build
    cp config.build ${MAINDIR}/${PROJECTDIR}/zm-build

    # Set repositories to use 90 instead of 1000
    if [ "${ZIMBRA_VER}" == "9.0.0" ]
    then
        sed -i 's/1000/90/g' ${MAINDIR}/${PROJECTDIR}/zm-build/rpmconf/Install/Util/utilfunc.sh
    fi

    # Patch zm-web-client with XSS fixes
    #git clone https://github.com/zimbra/zm-web-client
    #dos2unix ${MAINDIR}/${PROJECTDIR}/zm-web-client/WebRoot/js/zimbraMail/calendar/view/ZmQuickReminderDialog.js
    #patch -l ${MAINDIR}/${PROJECTDIR}/zm-web-client/WebRoot/js/zimbraMail/mail/view/ZmInviteMsgView.js zm-web-client-ZmInviteMsgView.patch
    #patch -l ${MAINDIR}/${PROJECTDIR}/zm-web-client/WebRoot/js/zimbraMail/voicemail/view/ZmCallListView.js zm-web-client-ZmCallListView.patch
    #patch -l ${MAINDIR}/${PROJECTDIR}/zm-web-client/WebRoot/js/zimbraMail/calendar/view/ZmQuickReminderDialog.js zm-web-client-ZmQuickReminderDialog.patch
    #patch -l ${MAINDIR}/${PROJECTDIR}/zm-web-client/WebRoot/js/zimbraMail/calendar/view/ZmReminderDialog.js zm-web-client-ZmReminderDialog.patch

    # Patch utilfunc.sh to install net-tools dependency
    patch -l ${MAINDIR}/${PROJECTDIR}/zm-build/rpmconf/Install/Util/utilfunc.sh zimbra-utilfunc.sh.patch

    # Patch zimbra-store.sh to fix issue when convertd directory doesn't exist else build will fail
    patch -l ${MAINDIR}/${PROJECTDIR}/zm-build/instructions/bundling-scripts/zimbra-store.sh zimbra-store.patch

    # Patch get_plat_tag.sh to enable support for additional distros
    patch -l ${MAINDIR}/${PROJECTDIR}/zm-build/rpmconf/Build/get_plat_tag.sh zimbra-alma.patch

    # Fix for certain situation when building using CI/CD
    mkdir -p ~/.ivy2/cache

    # Change to build directory and build Zimbra
    # Every module repo is pinned to an explicit upstream ref resolved
    # fail-closed against GitHub (see resolve_repo_refs); a repo with no safe
    # upstream ref aborts the build before any clone starts.
    cd ${MAINDIR}/${PROJECTDIR}/zm-build
    resolve_repo_refs || exit 1
    ENV_CACHE_CLEAR_FLAG=true ./build.pl --ant-options -DskipTests=true --ant-options -DskipCoverage=true --ant-options -DskipSonarScan=true "${GIT_OVERRIDE_ARGS[@]}"

    # Inform where archive can be found or error message if problem with build
    if [ $? == 0 ]
    then
        echo -e "\nZimbra archive file can be found under ${MAINDIR}/${PROJECTDIR}/BUILDS"
        echo -e "You can now unpack this and install/upgrade Zimbra\n"
    else
        echo -e "${YELLOW}\nThere was a problem with the build process, check output above!\n${NORMAL}"
    fi
}

cleanup() {
    echo "Cleaning up previous attempted builds..."
    echo "${PROJECTDIR} directory exists, cleaning up .staging content..."
    rm -rf ${MAINDIR}/${PROJECTDIR}/.staging
    echo "Removing cloned Zimbra repositories..."
    for DIR in `ls ${MAINDIR}/${PROJECTDIR}`
    do
        rm -rf ${MAINDIR}/${PROJECTDIR}/$DIR
    done
}

# Help for using the script
help() {
    echo -e "\n${CYAN}Zimbra Build Helper script!\n"
    echo -e "${YELLOW}Valid parameters are as follows:${NORMAL}\n"
    echo -e "  ${GREEN}--install-deps${NORMAL}\t - Installs required dependencies"
    echo -e "  ${GREEN}--build-zimbra${NORMAL}\t - Builds Zimbra"
    echo -e "  ${GREEN}--cleanup${NORMAL}\t\t - Cleanup previous attempted builds"
    echo -e "  ${GREEN}--help${NORMAL}\t\t - Shows this help screen\n"
    echo -e "${CYAN}At the beginning of the script these variables can be changed if you want:${NORMAL}"
    echo -e "${YELLOW}\nMAINDIR=${NORMAL}/home/git\n${YELLOW}PROJECTDIR=${NORMAL}zimbra\n"
    echo -e "${CYAN}Build summary step-by-step:\n${NORMAL}"
    echo -e "  ${YELLOW}1. Generate ssh key:${NORMAL} ssh-keygen -t rsa -b 4096 -C \"your_email@address\""
    echo -e "  ${YELLOW}2. Upload this to your GitHub profile:${NORMAL} https://github.com/settings/keys"
    echo -e "  ${YELLOW}3. Only OpenJDK 8 can be installed on the build server, remove other versions"
    echo -e "  ${YELLOW}4. Run:${NORMAL}./zimbra-build-helper.sh --install-deps"
    echo -e "  ${YELLOW}5. Copy either config.build.9 or config.build.10 to config.build"
    echo -e "  ${YELLOW}6. Run:${NORMAL}./zimbra-build-helper.sh --build-zimbra\n"
}

error() {
    echo -e "\nA parameter is required to run this script!"
    echo -e "Use --help for assistance\n"
}

# Colours
RED="\e[31m"
GREEN="\e[32m"
YELLOW="\e[33m"
CYAN="\e[36m"
NORMAL="\e[0m"

# Set parameter from value provided
PARMS=$1
case ${PARMS} in
    --install-deps)
        install_dependencies
        ;;
    --build-zimbra)
        build_zimbra
        ;;
    --cleanup)
        cleanup
        ;;
    --help)
        help
        ;;
    *)
        error
        ;;
esac
