# ZeroControl

Native iOS and macOS management client for ZeroClaw instances over ACP (Agent Client Protocol). Chat, dashboard, and management surfaces — a counterpart to NullClawUI for the ZeroClaw daemon.

## Features

- ACP client for ZeroClaw daemons
- Chat, dashboard, and management UI
- Shared Swift sources for macOS and iOS
- Swift 6 strict concurrency
- Apple frameworks only — does not host its own MCP servers, providers, or tools (those stay on the ZeroClaw daemon)

## Requirements

- Recent Xcode with Swift 6
- A reachable ZeroClaw daemon speaking ACP

## Building

Open the ZeroControl Xcode project, select the appropriate macOS or iOS scheme, and build.

## Architecture notes

Architecture mirrors NullClawUI: the app is a client, not a gateway. Providers, MCP servers, and tools remain on the ZeroClaw side.

## Status

Personal project. Preparing for public GitHub.

## License and support

This project is licensed under the MIT License (see LICENSE). The software is provided "as is", without warranty of any kind, including merchantability or fitness for a particular purpose. There is no guarantee of ongoing development, maintenance, or support.
