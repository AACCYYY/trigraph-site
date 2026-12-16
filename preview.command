#!/bin/bash
# Runs the site on your own Mac first: http://localhost:8130/
cd "$(dirname "$0")"
open "http://localhost:8130/" ; node serve.mjs site 8130
