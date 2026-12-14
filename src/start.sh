#!/bin/bash

# fail on error:
set -e -o pipefail

# This script starts the llama-server with the command line arguments
# specified in the environment variable LLAMA_SERVER_CMD_ARGS, ensuring
# that the server listens on port 3098. It also starts the handler.py
# script after the server is up and running.

cleanup() {
    echo "start.sh: Cleaning up..."
    pkill -P $$ # kill all child processes of the current script
    exit 0
}

CACHED_LLAMA_ARGS=""

# trap exit signals and call the cleanup function
trap cleanup SIGINT SIGTERM

# kill any existing llama-server processes
echo "start.sh: Stopping existing llama-server instances (if any)..."
{
    pkill llama-server 2>/dev/null
} || {
    echo "start.sh: No llama-server running"
}

# we have a string with all the command line arguments in the env var LLAMA_SERVER_CMD_ARGS;
# it contains a.e. "-hf modelname --ctx-size 4096 -ngl 999".

LLAMA_ARG_PORT=3098
# LLAMA_ARG_MODELS_MAX=1

# Make sure to set the Model line in Runpod to the general HuggingFace repo
#    But then set the LLAMA_ARG_HF_REPO to the specific file in the HF repo

# The following are the basic Environment variables for Runpod, 
#   you can copy-paste the following into the Raw editor to get started:
# LLAMA_ARG_HF_REPO=<name of the model with quant>
# LLAMA_CACHE=/runpod-volume/huggingface-cache/hub
# LLAMA_ARG_FLASH_ATTN=on

# The following are other settings which may be useful
# LLAMA_ARG_CTX_SIZE=<context size for the model>
# LLAMA_ARG_N_PREDICT=<usually 8192, but this can help guard against looping>
# LLAMA_ARG_LOG_VERBOSITY=<set to 4 to get more information, default is 3>

# This is an example for unsloth Gemma4 26b MTP
# LLAMA_ARG_HF_REPO=unsloth/gemma-4-26B-A4B-it-qat-GGUF:UD-Q4_K_XL
# LLAMA_ARG_CTX_SIZE=131072
# LLAMA_ARG_N_PREDICT=8192
# LLAMA_CACHE=/runpod-volume/huggingface-cache/hub
# LLAMA_ARG_SPEC_TYPE=draft-mtp
# LLAMA_ARG_SPEC_DRAFT_N_MAX=4
# LLAMA_ARG_FLASH_ATTN=on
# LLAMA_ARG_LOG_VERBOSITY=4

# If $LLAMA_ARG_HF_REPO empty then set to Gemma4 26B
# if [ -n "$LLAMA_ARG_HF_REPO" ]; then
#     echo "start.sh: Using Model $LLAMA_ARG_HF_REPO"
# else
#     echo "start.sh: HF Repo not specified, setting to default ggml-org/gemma-4-26B-A4B-it-GGUF"
#     LLAMA_ARG_HF_REPO="ggml-org/gemma-4-26B-A4B-it-GGUF"
# fi

# # If $LLAMA_CACHE empty then set to runpod cache dir
# if [ -n "$LLAMA_CACHE" ]; then
#     echo "start.sh: Using cache dir: $LLAMA_CACHE"
# else
#     echo "start.sh: Setting cache dir to runpod default: /runpod-volume/huggingface-cache/hub"
#     LLAMA_CACHE="/runpod-volume/huggingface-cache/hub"
# fi

# # If $LLAMA_ARG_CTX empty then set to maximum for default model
# if [ -n "$LLAMA_ARG_CTX" ]; then
#     echo "start.sh: Using cache dir: $LLAMA_CACHE"
# else
#     echo "start.sh: Setting context to 65536"
#     LLAMA_ARG_CTX=65536
# fi

echo "start.sh: Running /app/llama-server"

touch llama.server.log


LD_LIBRARY_PATH=/app /app/llama-server --no-warmup 2>&1 | tee llama.server.log &

LLAMA_SERVER_PID=$! # store the process ID (PID) of the background command

tries_so_far=0
MAX_TRIES=60

check_server_is_running() {
    # echo "start.sh: Checking if llama-server is done initializing... $tries_so_far"
    lcpp_status=$(curl -s http://localhost:${LLAMA_ARG_PORT}/health | jq -r '.status // empty' 2>/dev/null )
    # echo "start.sh: health status: $lcpp_status"
    
    [[ "$lcpp_status" == "ok" ]]

}

echo "start.sh: Waiting for llama-server to start..."

# wait for the server to start
until check_server_is_running; do
    tries_so_far=$((tries_so_far + 1))
    echo "start.sh: Checking if llama-server is done initializing... ${tries_so_far}/${MAX_TRIES}"

    if [[ $tries_so_far -ge $MAX_TRIES ]]; then
        echo "start.sh: ERROR: llama-server didn't start within ${MAX_TRIES}."
        exit 1
    fi

    sleep 1
done

echo "start.sh: llama-server is up and running, delegating to the handler script."

python3 -u handler.py $1
