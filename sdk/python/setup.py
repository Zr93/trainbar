"""Compatibility metadata for older setuptools bundled with macOS Python."""

from setuptools import find_packages, setup


setup(
    name="trainbar",
    version="0.1.0",
    description="Best-effort zero-dependency Python monitor for TrainBar",
    packages=find_packages(),
    python_requires=">=3.9",
    install_requires=[],
)
