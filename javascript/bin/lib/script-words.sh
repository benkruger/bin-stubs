#!/usr/bin/env bash

export SCRIPT_WORDS='
    const commands = (code) => {
      const found = [[]];
      let word;
      let quote = "";
      const end = () => {
        if (word !== undefined) found.at(-1).push(word);
        word = undefined;
      };
      for (const at of code) {
        if (at === quote) quote = "";
        else if (quote) word += at;
        else if (at === "\"" || at === "\x27") {
          quote = at;
          word ??= "";
        } else if (/\s/.test(at)) end();
        else if (";&|".includes(at)) {
          end();
          found.push([]);
        } else word = (word ?? "") + at;
      }
      end();
      return found;
    };
'
