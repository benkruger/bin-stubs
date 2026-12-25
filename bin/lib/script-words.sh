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
      for (let i = 0; i < code.length; i++) {
        const at = code[i];
        const redirects = at === "&" && ("<>".includes(code[i - 1] ?? " ") || code[i + 1] === ">");
        if (!quote && at === "$" && code[i + 1] === "(") {
          const from = i;
          let deep = 1;
          for (i += 2; i < code.length && deep > 0; i++) deep += code[i] === "(" ? 1 : code[i] === ")" ? -1 : 0;
          word = (word ?? "") + code.slice(from, i--);
        } else if (quote && at === quote) quote = "";
        else if (at === "\\" && (!quote || (quote === "\"" && "\\\"$`".includes(code[i + 1] ?? " ")))) word = (word ?? "") + (code[++i] ?? "");
        else if (quote) word += at;
        else if (at === "\"" || at === "\x27") {
          quote = at;
          word ??= "";
        } else if (/\s/.test(at)) end();
        else if (";&|()".includes(at) && !redirects) {
          end();
          found.push([]);
        } else word = (word ?? "") + at;
      }
      end();
      return found;
    };
'
