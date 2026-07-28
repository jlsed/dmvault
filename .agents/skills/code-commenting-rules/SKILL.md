---
name: code-commenting-rules
description: Rules and guidelines for adding code comments during generation. Use this skill when generating, editing, or refactoring code to ensure comments are only added to complex logic and not every front-end or design component.
---

# Code Commenting Guidelines

Guidelines for generating clean, maintainable code with appropriate documentation in this project.

## Core Rules

1. **Only Comment Complicated Logic**:
   - Add comments ONLY to non-obvious, complex functions, mathematical algorithms, security-critical code paths, and workarounds.
   - Example: Key derivation functions, encryption pipelines, or tricky permission checks.

2. **No Comments on Standard Front-End/Design Code**:
   - Avoid generating comments for standard UI layout, styling directives, Tailwind classes, or standard Svelte template bindings.
   - The UI markup and styling should remain clean and self-explanatory.

3. **Self-Documenting Code First**:
   - Use descriptive variable and function names to make the code readable without requiring inline explanations.
   - Refactor complicated logic into well-named helper functions rather than writing paragraphs of comments.
