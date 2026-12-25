#ifndef RUNNER_JUMP_LIST_H_
#define RUNNER_JUMP_LIST_H_

#include <windows.h>

#include <string>
#include <utility>
#include <vector>

// Marks a WM_COPYDATA message that carries a shortcut's id.
constexpr ULONG_PTR kShortcutMessage = 0x504B5343;

// What right-clicking the app in the taskbar shows: id and name.
void SetJumpList(const std::vector<std::pair<std::string, std::string>>& items);

// Hands "--shortcut=..." to the app that is already open. True if one took it.
bool HandToOpenApp(const std::vector<std::string>& arguments);

// A short click, low or high.
void PlayClick(bool high);

#endif  // RUNNER_JUMP_LIST_H_
